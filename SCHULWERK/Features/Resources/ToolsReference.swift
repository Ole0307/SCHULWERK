import Foundation

// MARK: - Werkzeugkatalog

enum ToolCategory: String, CaseIterable, Identifiable, Hashable {
    case network = "Netzwerk"
    case numbers = "Zahlen & Daten"
    case system = "System"
    case security = "Sicherheit"
    case development = "Entwicklung"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .network: return "network"
        case .numbers: return "number"
        case .system: return "internaldrive"
        case .security: return "lock.shield"
        case .development: return "chevron.left.forwardslash.chevron.right"
        }
    }
}

enum ToolID: String, CaseIterable, Identifiable, Hashable {
    case subnet
    case ipv6
    case bases
    case ascii
    case sizes
    case rates
    case raid
    case storage
    case ports
    case osi
    case mac
    case password
    case json
    case regex

    var id: String { rawValue }
}

struct ToolDefinition: Identifiable, Hashable {
    let id: ToolID
    let name: String
    let symbol: String
    let category: ToolCategory
    let summary: String
}

enum ToolCatalog {
    static let all: [ToolDefinition] = [
        ToolDefinition(id: .subnet, name: "Subnetting-Rechner", symbol: "square.grid.3x3", category: .network, summary: "IPv4-Netze berechnen, aufteilen und prüfen."),
        ToolDefinition(id: .ipv6, name: "IPv6-Grundlagen", symbol: "globe", category: .network, summary: "Adressen erweitern, kürzen und einordnen."),
        ToolDefinition(id: .ports, name: "Port-Referenz", symbol: "cable.connector", category: .network, summary: "Well-known Ports und Dienste nachschlagen."),
        ToolDefinition(id: .osi, name: "OSI & TCP/IP", symbol: "square.stack.3d.up", category: .network, summary: "Schichtenmodelle mit Protokollen und Geräten."),
        ToolDefinition(id: .mac, name: "MAC-Adressen", symbol: "network.badge.shield.half.filled", category: .network, summary: "Formate umwandeln und Adresstyp bestimmen."),
        ToolDefinition(id: .bases, name: "Zahlensysteme", symbol: "number.circle", category: .numbers, summary: "Binär, Dezimal und Hexadezimal umrechnen."),
        ToolDefinition(id: .ascii, name: "ASCII-Tabelle", symbol: "textformat.abc", category: .numbers, summary: "Zeichen, Dezimal, Hex und Binär."),
        ToolDefinition(id: .sizes, name: "Größenkonverter", symbol: "arrow.left.arrow.right.square", category: .numbers, summary: "Byte, KB, MB, GB und TB umrechnen."),
        ToolDefinition(id: .rates, name: "Datenraten", symbol: "speedometer", category: .numbers, summary: "Mbit/s, MB/s und Übertragungsdauer."),
        ToolDefinition(id: .raid, name: "RAID-Rechner", symbol: "externaldrive.badge.checkmark", category: .system, summary: "Kapazität und Ausfallsicherheit von RAID-Verbünden."),
        ToolDefinition(id: .storage, name: "Speicherplatz", symbol: "internaldrive", category: .system, summary: "Brutto, netto und Dateimengen abschätzen."),
        ToolDefinition(id: .password, name: "Passwortgenerator", symbol: "key.fill", category: .security, summary: "Starke Passwörter mit Entropieanzeige."),
        ToolDefinition(id: .json, name: "JSON-Formatter", symbol: "curlybraces", category: .development, summary: "JSON prüfen, formatieren und minifizieren."),
        ToolDefinition(id: .regex, name: "Regex-Tester", symbol: "text.magnifyingglass", category: .development, summary: "Reguläre Ausdrücke testen und Gruppen prüfen.")
    ]

    static func tools(in category: ToolCategory) -> [ToolDefinition] {
        all.filter { $0.category == category }
    }

    static func definition(for id: ToolID) -> ToolDefinition {
        all.first { $0.id == id } ?? all[0]
    }
}

// MARK: - Netzwerk-Referenz

struct PortInfo: Identifiable, Hashable {
    var id: Int { port * 10 + (transport == "TCP" ? 1 : 2) }
    let port: Int
    let service: String
    let transport: String
    let description: String
}

enum NetworkReference {
    static let ports: [PortInfo] = [
        PortInfo(port: 20, service: "FTP-Daten", transport: "TCP", description: "Datenkanal im aktiven FTP."),
        PortInfo(port: 21, service: "FTP", transport: "TCP", description: "Steuerkanal für Dateiübertragungen."),
        PortInfo(port: 22, service: "SSH / SFTP", transport: "TCP", description: "Verschlüsselte Remote-Shell und Dateitransfer."),
        PortInfo(port: 23, service: "Telnet", transport: "TCP", description: "Unverschlüsselte Remote-Shell (veraltet)."),
        PortInfo(port: 25, service: "SMTP", transport: "TCP", description: "Mailversand zwischen Mailservern."),
        PortInfo(port: 53, service: "DNS", transport: "TCP/UDP", description: "Namensauflösung."),
        PortInfo(port: 67, service: "DHCP Server", transport: "UDP", description: "Vergabe von IP-Konfigurationen."),
        PortInfo(port: 68, service: "DHCP Client", transport: "UDP", description: "Abholung der IP-Konfiguration."),
        PortInfo(port: 69, service: "TFTP", transport: "UDP", description: "Einfacher Dateitransfer, z. B. für Firmware."),
        PortInfo(port: 80, service: "HTTP", transport: "TCP", description: "Unverschlüsselte Webseiten."),
        PortInfo(port: 88, service: "Kerberos", transport: "TCP/UDP", description: "Authentifizierung in Active Directory."),
        PortInfo(port: 110, service: "POP3", transport: "TCP", description: "Abruf von E-Mails."),
        PortInfo(port: 119, service: "NNTP", transport: "TCP", description: "Network News Transfer Protocol."),
        PortInfo(port: 123, service: "NTP", transport: "UDP", description: "Zeitsynchronisation."),
        PortInfo(port: 135, service: "MS RPC", transport: "TCP", description: "Remote Procedure Calls unter Windows."),
        PortInfo(port: 137, service: "NetBIOS Name", transport: "UDP", description: "Namensauflösung im Windows-Netz."),
        PortInfo(port: 138, service: "NetBIOS Datagram", transport: "UDP", description: "Browsing und Datagrammdienste."),
        PortInfo(port: 139, service: "NetBIOS Session", transport: "TCP", description: "Datei- und Druckerdienste."),
        PortInfo(port: 143, service: "IMAP", transport: "TCP", description: "Mailabruf mit Server-Synchronisation."),
        PortInfo(port: 161, service: "SNMP", transport: "UDP", description: "Monitoring von Netzwerkgeräten."),
        PortInfo(port: 162, service: "SNMP-Trap", transport: "UDP", description: "Ereignismeldungen an das Management."),
        PortInfo(port: 179, service: "BGP", transport: "TCP", description: "Routing zwischen autonomen Systemen."),
        PortInfo(port: 389, service: "LDAP", transport: "TCP", description: "Verzeichnisdienst-Abfragen."),
        PortInfo(port: 443, service: "HTTPS", transport: "TCP", description: "Verschlüsselte Webseiten via TLS."),
        PortInfo(port: 445, service: "SMB", transport: "TCP", description: "Windows-Datei- und Druckerfreigaben."),
        PortInfo(port: 464, service: "Kerberos Passwort", transport: "TCP/UDP", description: "Passwortänderung im Kerberos-Umfeld."),
        PortInfo(port: 465, service: "SMTPS", transport: "TCP", description: "SMTP über TLS (implizit)."),
        PortInfo(port: 500, service: "ISAKMP / IKE", transport: "UDP", description: "Schlüsselaustausch für IPsec."),
        PortInfo(port: 514, service: "Syslog", transport: "UDP", description: "Zentrale Protokollierung."),
        PortInfo(port: 515, service: "LPD", transport: "TCP", description: "Druckdienst im Netzwerk."),
        PortInfo(port: 548, service: "AFP", transport: "TCP", description: "Apple Filing Protocol."),
        PortInfo(port: 587, service: "SMTP Submission", transport: "TCP", description: "Mailversand durch Clients mit STARTTLS."),
        PortInfo(port: 631, service: "IPP", transport: "TCP", description: "IP Printing, z. B. CUPS."),
        PortInfo(port: 636, service: "LDAPS", transport: "TCP", description: "LDAP über TLS."),
        PortInfo(port: 989, service: "FTPS-Daten", transport: "TCP", description: "FTP über TLS, Datenkanal."),
        PortInfo(port: 990, service: "FTPS", transport: "TCP", description: "FTP über TLS, Steuerkanal."),
        PortInfo(port: 993, service: "IMAPS", transport: "TCP", description: "IMAP über TLS."),
        PortInfo(port: 995, service: "POP3S", transport: "TCP", description: "POP3 über TLS."),
        PortInfo(port: 1024, service: "Reserviert", transport: "TCP/UDP", description: "Erster dynamischer Portbereich."),
        PortInfo(port: 1194, service: "OpenVPN", transport: "TCP/UDP", description: "VPN-Tunnel."),
        PortInfo(port: 1433, service: "MS SQL Server", transport: "TCP", description: "Microsoft SQL Server."),
        PortInfo(port: 1521, service: "Oracle DB", transport: "TCP", description: "Oracle-Datenbanklistener."),
        PortInfo(port: 1723, service: "PPTP", transport: "TCP", description: "Veraltetes VPN-Protokoll."),
        PortInfo(port: 2049, service: "NFS", transport: "TCP/UDP", description: "Network File System."),
        PortInfo(port: 3128, service: "Squid Proxy", transport: "TCP", description: "HTTP-Proxy."),
        PortInfo(port: 3306, service: "MySQL / MariaDB", transport: "TCP", description: "Datenbankzugriff."),
        PortInfo(port: 3389, service: "RDP", transport: "TCP", description: "Remote Desktop Protocol."),
        PortInfo(port: 5432, service: "PostgreSQL", transport: "TCP", description: "Datenbankzugriff."),
        PortInfo(port: 5672, service: "AMQP", transport: "TCP", description: "Message-Broker, z. B. RabbitMQ."),
        PortInfo(port: 5900, service: "VNC", transport: "TCP", description: "Remote-Bildschirmübertragung."),
        PortInfo(port: 6379, service: "Redis", transport: "TCP", description: "In-Memory-Datenspeicher."),
        PortInfo(port: 8080, service: "HTTP-Alt", transport: "TCP", description: "Alternativer HTTP-Port, oft Proxy."),
        PortInfo(port: 8443, service: "HTTPS-Alt", transport: "TCP", description: "Alternativer HTTPS-Port."),
        PortInfo(port: 9090, service: "Web-Admin", transport: "TCP", description: "Häufiger Port für Admin-Oberflächen."),
        PortInfo(port: 9200, service: "Elasticsearch", transport: "TCP", description: "Suchmaschine, REST-API."),
        PortInfo(port: 27017, service: "MongoDB", transport: "TCP", description: "Dokumentendatenbank.")
    ]
}

struct OSILayer: Identifiable, Hashable {
    var id: Int { number }
    let number: Int
    let name: String
    let pdu: String
    let protocols: String
    let devices: String
    let summary: String
}

struct TCPIPLayer: Identifiable, Hashable {
    var id: Int { number }
    let number: Int
    let name: String
    let protocols: String
    let summary: String
}

enum Osimodel {
    static let osi: [OSILayer] = [
        OSILayer(number: 7, name: "Anwendung", pdu: "Daten", protocols: "HTTP, HTTPS, DNS, SMTP, SSH, FTP", devices: "Endgeräte, Gateways", summary: "Schnittstelle für Anwendungen und Dienste."),
        OSILayer(number: 6, name: "Darstellung", pdu: "Daten", protocols: "TLS, SSL, JPEG, MPEG, ASCII", devices: "Endgeräte", summary: "Kodierung, Kompression und Verschlüsselung."),
        OSILayer(number: 5, name: "Sitzung", pdu: "Daten", protocols: "RPC, NetBIOS, PPTP", devices: "Endgeräte", summary: "Aufbau, Verwaltung und Abbau von Sitzungen."),
        OSILayer(number: 4, name: "Transport", pdu: "Segment", protocols: "TCP, UDP, QUIC", devices: "Firewalls, Load Balancer", summary: "Zuverlässige Ende-zu-Ende-Übertragung, Ports."),
        OSILayer(number: 3, name: "Vermittlung", pdu: "Paket", protocols: "IPv4, IPv6, ICMP, OSPF, BGP", devices: "Router, Layer-3-Switches", summary: "Logische Adressierung und Routing zwischen Netzen."),
        OSILayer(number: 2, name: "Sicherung", pdu: "Frame", protocols: "Ethernet, VLAN, ARP, PPP", devices: "Switches, Bridges, WLAN-AP", summary: "MAC-Adressierung und Fehlererkennung im LAN."),
        OSILayer(number: 1, name: "Bitübertragung", pdu: "Bit", protocols: "Ethernet-PHY, Wi-Fi-PHY, DSL", devices: "Hubs, Repeater, Kabel, NICs", summary: "Physische Übertragung von Signalen." )
    ]

    static let tcpip: [TCPIPLayer] = [
        TCPIPLayer(number: 4, name: "Anwendung", protocols: "HTTP, HTTPS, DNS, SMTP, SSH", summary: "Dienste und Anwendungsprotokolle."),
        TCPIPLayer(number: 3, name: "Transport", protocols: "TCP, UDP", summary: "Ports, Verbindungen und Zuverlässigkeit."),
        TCPIPLayer(number: 2, name: "Internet", protocols: "IPv4, IPv6, ICMP", summary: "Adressierung und Routing."),
        TCPIPLayer(number: 1, name: "Netzzugang", protocols: "Ethernet, ARP, WLAN", summary: "Physikalische Übertragung und MAC-Adressen.")
    ]
}
