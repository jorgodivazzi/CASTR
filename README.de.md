<p align="center">
  <img src="CASTR/Assets.xcassets/AppIcon.appiconset/AppIcon.png" alt="CASTR-App-Symbol" width="96" height="96">
</p>

<h1 align="center">CASTR</h1>

<p align="center">Ein unabhängiger Podcast-Player für iOS auf Basis öffentlicher RSS-Feeds.</p>
<p align="center"><a href="README.md">English</a> · <a href="README.de.md">Deutsch</a></p>

Mit CASTR entdeckst du Podcasts, streamst Folgen direkt von den Anbietern und verwaltest deine Mediathek auf dem Gerät. Die SwiftUI-App benötigt weder ein CASTR-Konto noch einen eigenen CASTR-Server.

## Funktionen

- Podcasts über den optionalen Podcast Index oder ohne Schlüssel über Apple Podcasts Search entdecken. Öffentliche RSS-Feeds lassen sich direkt hinzufügen.
- Nach deutschen und englischen Ergebnissen filtern. Ohne auswertbare Sprachangabe erscheinen Podcasts in beiden Filtern.
- Folgen streamen, in eine Warteschlange aufnehmen und fortsetzen. Geschwindigkeit, Sprungintervalle und Intro- oder Outro-Sprünge einstellen sowie den Sleep-Timer nutzen.
- Shownotes lesen, Kapitel ansteuern, verknüpfte Transkripte laden und Folgenlinks teilen.
- Folgen offline speichern und Downloads verwalten. Abonnements lassen sich per OPML importieren und exportieren.
- Die Wiedergabe über Sperrbildschirm und Kontrollzentrum steuern. CarPlay-Audio benötigt die passende Apple-Berechtigung und ein Provisioning-Profil.
- Optional einen Bitcoin-Kurs aus der integrierten Quelle oder einer eigenen HTTPS-Quelle anzeigen.

## Erste Schritte

Du brauchst einen Mac mit einer aktuellen Xcode-Installation und einen iOS-Simulator oder ein Gerät mit iOS 17 oder neuer. Xcode lädt die Swift-Paketabhängigkeit über das Netzwerk.

1. Klone das Repository und öffne `CASTR.xcodeproj` in Xcode.
2. Wähle das Schema `CASTR` und einen iOS-Simulator.
3. Starte den Build und die App. Podcast-Index-Zugangsdaten sind dafür nicht nötig.

Für ein echtes Gerät wählst du unter **Signing & Capabilities** dein eigenes Entwicklungsteam und eine eindeutige Bundle-ID. Das Projekt enthält die CarPlay-Audio-Berechtigung, für signierte Geräte-Builds ist ein genehmigtes Profil nötig. Die [Entwicklungshinweise](docs/development.md) erläutern die Einrichtung.

### Optionale Podcast-Index-Suche

Kopiere `CASTR/Secrets.xcconfig.example` nach `CASTR/Secrets.xcconfig` und trage deinen Podcast-Index-Schlüssel und dein Secret ein. Git ignoriert die lokale Datei. Ohne Zugangsdaten verwendet die Suche Apple Podcasts Search.

In einer App eingebettete Zugangsdaten lassen sich aus dem Binary auslesen. Übertrage lokale Secrets nicht in Git und berücksichtige dieses Risiko vor einer Verteilung.

## Datenschutz und Netzwerk

Podcast Index und Apple Search dienen der Suche. Folgen und Audiodateien lädt die App aus öffentlichen Feeds und von den Medien-URLs der Anbieter. CASTR betreibt keinen Audio-Proxy. Direkte Anfragen können die öffentliche IP-Adresse und den Zeitpunkt der Anfrage gegenüber den kontaktierten Diensten und Anbietern offenlegen. Die systemweite VPN-Routingkonfiguration bleibt wirksam.

Die App benötigt kein Konto und enthält kein Analytics-SDK und keine Werbe-ID. Mediatheksdaten bleiben lokal. Die optionale Kursabfrage enthält keine Podcast- oder Mediatheksdaten. Hinweise für vertrauliche Meldungen stehen unter [Sicherheit](SECURITY.md).

## Projektübersicht

- [Architektur und Quellcode](docs/architecture.md)
- [Entwicklung, Signierung und manuelle Prüfungen](docs/development.md)
- [Mitwirken](CONTRIBUTING.md)
- [Sicherheitsmeldungen](SECURITY.md)
- [MIT-Lizenz](LICENSE)

Der [TestFlight-Workflow](.github/workflows/testflight.yml) lädt nach manuellem Start einen Build hoch. Dafür benötigt er die Signierungs- und App-Store-Connect-Secrets des Projektteams.

## Lizenz

CASTR steht unter der [MIT-Lizenz](LICENSE). Für Drittanbieter-Abhängigkeiten und Podcast-Inhalte gelten deren eigene Bedingungen.
