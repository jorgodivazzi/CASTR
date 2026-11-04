# CASTR

**Ein fokussierter Podcast-Player fürs iPhone auf Basis offener RSS-Feeds.**

[English](README.md) · [Deutsch](README.de.md)

Mit CASTR kannst du öffentliche Podcasts entdecken, Folgen direkt von ihren Anbietern streamen und deine Mediathek lokal auf dem Gerät führen.

## Funktionen

- **Podcasts entdecken:** Suche über den Podcast Index, sofern Zugangsdaten eingerichtet sind; ohne API-Schlüssel dient Apple Podcasts Search als Ersatz. Öffentliche RSS-Feeds lassen sich direkt hinzufügen.
- **Sprachfilter:** Durchsuche deutsche und englische Ergebnisse. Fehlt im Katalog oder RSS-Feed eine auswertbare Sprachangabe, erscheint der Podcast in beiden Filtern.
- **Streamen und fortsetzen:** Audio kommt direkt aus dem RSS-Feed des Anbieters. Warteschlange und Wiedergabeposition werden pro Folge gespeichert.
- **Wiedergabesteuerung:** Stelle Geschwindigkeit und Sprungintervalle ein, konfiguriere Intro- und Outro-Sprünge pro Podcast und nutze den Sleep-Timer.
- **Folgendetails:** Lies Shownotes, springe zu Kapiteln, lade verknüpfte Transkripte bei Bedarf und teile Folgenlinks.
- **Offline hören:** Lade einzelne Folgen auf das Gerät, sieh ihren Speicherbedarf und lösche sie einzeln oder gesammelt.
- **Apple-Integration:** Steuere die Wiedergabe über „Now Playing“ auf dem Sperrbildschirm und im Kontrollzentrum. CASTR enthält außerdem einen CarPlay-Audiobereich, der Apples Berechtigungs- und Signierungsanforderungen unterliegt.
- **Optionaler Bitcoin-Kurs:** Zeige den Bitcoin-Kurs im App-Header an und wähle in den Einstellungen die integrierte oder eine eigene Kursquelle.

## Podcast- und Netzwerkzugriff

Podcast Index und Apple Search dienen der Suche. Folgen und Audiodateien werden weiterhin über den öffentlichen RSS-Feed des jeweiligen Podcasts bezogen. CASTR streamt direkt von den Anbietern und betreibt keinen Audio-Proxy oder Podcast-Server.

Die App benötigt kein Konto und enthält kein Analytics-SDK, keine Werbe-ID und keine von CASTR erzeugte Nutzerkennung. Netzwerkzugriffe erfolgen über die normalen iOS-Netzwerkdienste; CASTR überschreibt oder blockiert keine systemweite VPN-Verbindung. Bei direkten Verbindungen sehen Katalog-, Feed-, Cover- und Audioanbieter die öffentliche IP-Adresse des Geräts sowie den Zeitpunkt der Anfragen. Bei einer Kursabfrage werden keine Podcast- oder Mediathekdaten mitgeschickt.

1. Öffne CASTR.xcodeproj in Xcode.
2. Wähle das Schema CASTR und einen iOS-Simulator oder ein verbundenes iPhone.
3. Falls Xcode danach fragt, wähle unter „Signing & Capabilities“ ein Entwicklungsteam und starte die App.

Die Suche über den Podcast Index ist optional. Für lokale Builds kopierst du CASTR/Secrets.xcconfig.example nach CASTR/Secrets.xcconfig und trägst API-Schlüssel und Secret ein. Die lokale Datei wird von Git ignoriert. Ohne Zugangsdaten verwendet die Podcast-Suche Apples öffentliche iTunes-Search-API.

Für den manuellen TestFlight-Workflow müssen in GitHub diese Repository-Secrets eingerichtet sein: APPLE_TEAM_ID, ASC_API_KEY_ID, ASC_API_ISSUER_ID, ASC_API_KEY_P8, PODCAST_INDEX_KEY und PODCAST_INDEX_SECRET. API-Schlüssel und der private App-Store-Connect-Schlüssel gehören nicht ins Repository. Podcast-Index-Zugangsdaten, die in einer App ausgeliefert werden, können von entschlossenen Nutzern aus dem App-Binary extrahiert werden.

## Verfügbarkeit von CarPlay

CarPlay-Unterstützung in Entwicklungs-Builds hängt von der passenden Simulator- oder Gerätekonfiguration ab. Für eine Veröffentlichung im App Store verlangt Apple das CarPlay-Audio-Entitlement und ein dazu passendes Provisioning-Profil. Apple muss die Berechtigung für die App freischalten; bis dahin kann die CarPlay-Szene nicht in einer signierten Produktionsversion enthalten sein. Details stehen in [Apples Hinweisen zum CarPlay-Entitlement](https://developer.apple.com/documentation/carplay/requesting-carplay-entitlements).

## Offline-Speicher

Heruntergeladene Folgen werden einzeln im lokalen Application-Support-Bereich der App gespeichert. Sie bleiben auf dem Gerät, bis du sie entfernst. Die Mediathek zeigt die gesamte Downloadgröße an und unterstützt das Löschen einzelner Folgen oder aller Downloads. Nach einem Feed-Abgleich kann CASTR markieren, wenn eine Folge nicht mehr im RSS-Feed gelistet ist; die lokale Kopie bleibt dabei verfügbar.

## Projekt

Die iOS-App ist mit SwiftUI umgesetzt. Suche, RSS-Auswertung, Wiedergabe, Downloads und Apple-Systemintegration laufen in der App. Ein CASTR-eigenes Konto oder Backend ist nicht erforderlich.
