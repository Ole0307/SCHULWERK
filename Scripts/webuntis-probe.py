#!/usr/bin/env python3
"""Prüft den echten WebUntis-JSON-RPC-Ablauf und jede Methode einzeln.

Das Passwort kommt aus UNTIS_PASSWORD, aus stdin (`--password-stdin`) oder mit
`--keychain` aus dem macOS-Schlüsselbund (Eintrag der SCHULWERK-App). Es wird
niemals ausgegeben, Sitzungs-IDs nur als Länge.

Beispiele:
  Scripts/webuntis-probe.py --keychain
  UNTIS_PASSWORD=… Scripts/webuntis-probe.py
  Scripts/webuntis-probe.py --keychain --server … --school … --user …
"""

from __future__ import annotations

import argparse
import base64
import datetime as dt
import json
import os
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request

APP_CONFIG = os.path.expanduser("~/Library/Application Support/SCHULWERK/schulwerk.json")
KEYCHAIN_SERVICE = "de.schulwerk.webuntis"


def load_app_config() -> dict:
    try:
        with open(APP_CONFIG, encoding="utf-8") as handle:
            return json.load(handle).get("webUntis") or {}
    except (OSError, json.JSONDecodeError):
        return {}


def read_keychain_secret(account: str) -> str:
    result = subprocess.run(
        ["security", "find-generic-password", "-w", "-s", KEYCHAIN_SERVICE, "-a", account],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        raise SystemExit(
            "Schlüsselbundzugriff fehlgeschlagen (Code %d). Bitte im Dialog erlauben "
            "oder UNTIS_PASSWORD setzen." % result.returncode
        )
    return result.stdout.strip()


def date_code(days_from_today: int = 0) -> int:
    day = dt.date.today() + dt.timedelta(days=days_from_today)
    return day.year * 10000 + day.month * 100 + day.day


def classify(method: str, code, message: str) -> str:
    if code is None:
        return "ok"
    lower = (message or "").lower()
    if method == "authenticate":
        return "Anmeldefehler"
    # WebUntis nutzt -8509 sowohl für fehlende Rechte ("no right for …") als
    # auch für abgelaufene Sitzungen. Der Text entscheidet zuerst.
    if any(word in lower for word in ("no right", "no permission", "not allowed", "forbidden", "permission", "berechtig")):
        return "Berechtigungsfehler"
    if code == -8509 or "session" in lower or "sitzung" in lower or "not authenticated" in lower:
        return "Session-Fehler"
    if code in (-8520, -8504):
        return "Berechtigungsfehler"
    if code in (-8500, -8501, -8502, -8503):
        return "Anfragefehler (Parameter/Schule)"
    return "Serverfehler"


class Probe:
    def __init__(self, base: str, school: str, user: str, password: str):
        self.base = base.rstrip("/")
        self.school = school
        self.user = user
        self.password = password
        self.session_id: str | None = None
        self.login_result: dict = {}

    @property
    def endpoint(self) -> str:
        return "%s/WebUntis/jsonrpc.do?school=%s" % (
            self.base,
            urllib.parse.quote(self.school, safe=""),
        )

    def cookie_header(self) -> str:
        if not self.session_id:
            return ""
        school_b64 = base64.b64encode(self.school.encode()).decode()
        return "JSESSIONID=%s; schoolname=_%s" % (self.session_id, school_b64)

    def request(self, method: str, params: dict, with_session: bool = True):
        payload = {"id": "probe", "method": method, "params": params, "jsonrpc": "2.0"}
        headers = {
            "Content-Type": "application/json",
            "Accept": "application/json",
            "User-Agent": "SCHULWERK-probe/1.1.0 (macOS)",
        }
        cookie = self.cookie_header() if with_session else ""
        if cookie:
            headers["Cookie"] = cookie
        request = urllib.request.Request(
            self.endpoint,
            data=json.dumps(payload).encode(),
            method="POST",
            headers=headers,
        )
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                return response.status, json.loads(response.read().decode("utf-8", "replace")), response.headers
        except urllib.error.HTTPError as error:
            body = error.read().decode("utf-8", "replace")
            try:
                root = json.loads(body)
            except json.JSONDecodeError:
                root = {"raw": body}
            return error.code, root, error.headers
        except Exception as error:  # noqa: BLE001
            return -1, {"transportError": str(error)}, {}

    def call(self, method: str, params: dict, with_session: bool = True):
        status, root, _ = self.request(method, params, with_session)
        code = None
        message = ""
        if isinstance(root.get("error"), dict):
            code = root["error"].get("code")
            message = root["error"].get("message", "")
        elif (
            isinstance(root.get("result"), dict)
            and isinstance(root["result"].get("code"), int)
            and root["result"]["code"] < 0
        ):
            code = root["result"].get("code")
            message = root["result"].get("message", "")
        elif "transportError" in root:
            message = root["transportError"]

        result = root.get("result")
        records = None
        if code is None and isinstance(result, list):
            records = len(result)
        elif code is None and isinstance(result, dict):
            if isinstance(result.get("periodsWithAbsences"), list):
                records = len(result["periodsWithAbsences"])
            elif result:
                records = 1

        print(
            "  %-26s HTTP %-3d ok=%-5s code=%-5s %-26s records=%-4s%s"
            % (
                method,
                status,
                code is None,
                code if code is not None else "-",
                classify(method, code, message),
                records if records is not None else "-",
                ("  message=%r" % message) if message else "",
            )
        )
        if code is None and isinstance(result, dict):
            print("      result-keys=%s" % sorted(result.keys()))
        return code, message, result

    def login(self) -> bool:
        print("[1] Anmeldung")
        code, message, result = self.call(
            "authenticate",
            {"user": self.user, "password": self.password, "client": "SCHULWERK-probe"},
            with_session=False,
        )
        if code is not None or not isinstance(result, dict):
            print("  ERGEBNIS: Anmeldung fehlgeschlagen (%r)" % message)
            return False
        session = result.get("sessionId")
        if not isinstance(session, str) or not session:
            print("  FEHLER: keine sessionId in der Antwort; keys=%s" % sorted(result.keys()))
            return False
        self.session_id = session
        self.login_result = result
        print(
            "  Sitzung len=%d personType=%s personId=%s klasseId=%s"
            % (
                len(session),
                result.get("personType"),
                result.get("personId"),
                result.get("klasseId"),
            )
        )
        return True

    def logout(self) -> None:
        print("[9] Abmeldung")
        self.call("logout", {})


def main() -> int:
    state = load_app_config()
    parser = argparse.ArgumentParser()
    parser.add_argument("--server", default=state.get("server") or "")
    parser.add_argument("--school", default=state.get("school") or "")
    parser.add_argument("--user", default=state.get("username") or "")
    parser.add_argument("--keychain", action="store_true")
    parser.add_argument("--password-stdin", action="store_true")
    args = parser.parse_args()

    if not (args.server and args.school and args.user):
        parser.error("Server, Schule und Benutzer fehlen")

    base = args.server if "://" in args.server else "https://" + args.server
    password = os.environ.get("UNTIS_PASSWORD", "")
    if not password and args.password_stdin:
        password = sys.stdin.readline().rstrip("\n")
    if not password and args.keychain:
        account = state.get("credentialKey") or "webuntis|%s|%s|%s" % (
            base.split("://", 1)[1].lower(),
            args.school.lower(),
            args.user.lower(),
        )
        password = read_keychain_secret(account)
    if not password:
        parser.error("Kein Passwort: UNTIS_PASSWORD setzen, stdin oder --keychain verwenden")

    print("Server=%s Schule=%s Benutzer=%s" % (base, args.school, args.user))
    probe = Probe(base, args.school, args.user, password)

    if not probe.login():
        return 2

    class_id = probe.login_result.get("klasseId") or 0
    person_type = probe.login_result.get("personType")
    person_id = probe.login_result.get("personId") or 0

    print("[2] Sitzungsprüfung (getLatestImportTime)")
    probe.call("getLatestImportTime", {})

    print("[3] Stundenplan")
    element = {"id": class_id or person_id or 1, "type": 1 if class_id else (5 if person_type == 5 else 2), "keyType": "id"}
    options = {"startDate": date_code(-21), "endDate": date_code(84), "element": element}
    probe.call("getTimetable", {"options": options})
    probe.call("getTimetable", options)

    print("[4] Vertretungen")
    probe.call("getSubstitutions", {"startDate": date_code(-3), "endDate": date_code(28), "departmentId": 0})
    probe.call("getSubstitutions", {"startDate": date_code(-3), "endDate": date_code(28)})

    print("[5] Prüfungstypen")
    code, message, types = probe.call("getExamTypes", {})
    type_ids = []
    if code is None and isinstance(types, list):
        type_ids = [entry.get("id") for entry in types if isinstance(entry, dict) and entry.get("id") is not None]

    print("[6] Prüfungen")
    probe.call("getExams", {"examTypeId": 0, "startDate": date_code(-45), "endDate": date_code(180)})
    for type_id in type_ids[:4]:
        probe.call("getExams", {"examTypeId": type_id, "startDate": date_code(-45), "endDate": date_code(180)})

    print("[7] Abwesenheiten")
    probe.call("getTimetableWithAbsences", {"options": {"startDate": date_code(-60), "endDate": date_code(30)}})
    probe.call("getTimetableWithAbsences", {"startDate": date_code(-60), "endDate": date_code(30)})

    print("[8] Stammdaten")
    probe.call("getSubjects", {})
    probe.call("getKlassen", {})

    probe.logout()
    return 0


if __name__ == "__main__":
    sys.exit(main())
