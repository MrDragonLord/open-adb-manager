# Open ADB Manager — Android-Apps verwalten und deaktivieren

[English](../README.md) · [Русский](README.ru.md) · Deutsch · [Español](README.es.md)

Mit Open ADB Manager verwaltest du Android-Apps unter Windows, Linux und macOS.
Verbinde dein Smartphone per USB oder WLAN, suche nach einem Paketnamen und
deaktiviere die App für den aktuellen Android-Nutzer. Die Auswahl lässt sich
speichern und auf einem anderen Gerät wiederverwenden.

**[Download für Windows, Linux oder macOS](https://github.com/MrDragonLord/open-adb-manager/releases/latest)** · [Aus dem Quellcode bauen](../CONTRIBUTING.md#build)

![App-Liste mit Paketnamen, Versionen und APK-Größen](screenshots/apps-de.png)

## Erste Verbindung

1. Entpacke das Archiv für dein Betriebssystem vollständig.
   Starte `OpenADBManager.exe` unter Windows, `./open-adb-manager` unter Linux
   oder `Open ADB Manager.app` unter macOS ab Version 12 (Apple Silicon und Intel).
   Für Debian und Ubuntu gibt es auch ein `.deb`-Paket.
2. Installiere die [Android SDK Platform-Tools](https://developer.android.com/tools/releases/platform-tools).
   Falls `adb` nicht gefunden wird, wähle die Datei unter **Einstellungen →
   Externe Programme** aus.
3. Aktiviere **USB-Debugging** in den Entwickleroptionen. Schließe das Smartphone
   mit einem Datenkabel an, entsperre es und bestätige den Zugriff. Die App-Liste
   wird automatisch geladen.

Ab Android 11 kannst du **Über WLAN verbinden → Koppeln** wählen. Übernimm
IP-Adresse, Port und sechsstelligen Code aus dem Kopplungsdialog des Telefons.
Für **Verbinden** brauchst du den Port von der Hauptseite **Drahtloses Debugging**.
Er unterscheidet sich meist vom Port für die Kopplung.

## Eine App deaktivieren und wieder aktivieren

Markiere ein bekanntes Paket, wähle **Deaktivieren → Anwenden** und prüfe
den Paketnamen im Bestätigungsdialog. Um die Änderung rückgängig zu machen,
öffne **Deaktiviert**, markiere dasselbe Paket und wähle **Aktivieren**.

**Vorlage speichern** schreibt pro Zeile einen Paketnamen in eine Textdatei.
**Vorlage laden** markiert die passenden Pakete. Vor dem Anwenden kannst du
die Auswahl anpassen.

> [!WARNING]
> Wenn du Systemkomponenten deaktivierst, können Startbildschirm, Tastatur
> oder Netzverbindung ausfallen. **APK sichern** speichert die Installationsdateien
> ohne Konten und App-Daten. **Wiederherstellen** funktioniert nur, wenn auf
> dem Gerät noch eine Kopie des Pakets vorhanden ist.

## Weitere Funktionen

- Ziehe eine APK oder einen für dein Gerät passenden Satz von Split-APKs
  ins Fenster. Split-APKs werden als `.apks` exportiert. OBB-Dateien und die
  automatische Auswahl der Gerätevariante werden nicht unterstützt.
- Unter **APK installieren → APK-Liste speichern** kannst du die Warteschlange
  für ein weiteres Gerät sichern. Lege die `.apklist` zu den Installationsdateien
  und ziehe die Liste zum Prüfen ins Fenster.
- Unter **Werkzeuge** kannst du Bildschirmfotos und Videos aufnehmen,
  Anzeigeeinstellungen ändern und Prozesse ansehen. Für die Liveübertragung
  brauchst du eine separate Installation von `scrcpy`.
- Unter **Konsole** kannst du Befehle ausführen und logcat filtern. Prüfe
  vor dem Ausführen die Seriennummer des Zielgeräts.

Die App kommt ohne Benutzerkonto, Werbung, Nutzungsanalyse und kostenpflichtige
Funktionen aus.

Für App-Symbole und Namen kopiert Open ADB Manager beim Verbinden ein kleines
[Hilfsprogramm](../device/src/org/openadb/manager/Catalog.java) auf das Gerät,
führt es über ADB aus und löscht es danach. Wenn du diesen Schritt überspringen
möchtest, deaktiviere **Daten bei jeder Verbindung laden** in den **Einstellungen**.

[Build, Tests und Übersetzungen](../CONTRIBUTING.md) · [MIT-Lizenz](../LICENSE)
