# Hinweise für jeden Claude-Lauf in diesem Repo

Stand: 16.12.2026. Auftraggeber: Christoph (Inhaber). Dieses Spiel wird autonom gebaut. Diese Datei gilt für jeden Bau-Lauf.
Messlatte und Fertig-Checkliste mit Quellen stehen im Agentur-Strategie-Dokument (Abschnitt „Factory Game (Molten Mates)“).

## Christophs Ziel

- Das Spiel soll bald auf Steam erscheinen und **richtig stark in der Qualität** sein.
- **Man darf nicht sehen, dass es mit KI gebaut wurde.** Einheitlicher Stil, keine Platzhalter, keine Debug-Texte, keine generischen Texte.
- Vision: große Welt, Fabrik als langer Hauptstrang, viele Nebenaktivitäten, die Spieler lange binden. Version 1 bleibt aber klein und rund, der Rest kommt als Update (Early Access).

## Prioritäten bis 31.12.2026 (vor neuen Stufen)

1. **Die ersten 30 Minuten polieren.** Ein Fremder muss ohne Hilfe einsteigen können, ohne Absturz und ohne Sackgasse. Diese Minuten zeigt später der Trailer.
2. **Grafik auf Store-Niveau.** Letztes Art-Review (`docs/REVIEW.md`, 06.10.): Schnitt 6,1, kein Bild bestanden. Ziel nach `docs/ART_BIBLE.md` Abschnitt 14: Schnitt mindestens 8, kein Punkt unter 6. Die drei Mängel aus dem Review zuerst prüfen (Held ohne Gesicht, alles orange, Enthüllung sieht nach Debug aus).
3. **Kein Asset-Flip-Eindruck.** Figuren und Hauptgebäude dürfen nicht unverändert aus bekannten Gratis-Packs (KayKit, Kenney) kommen. Spieler erkennen sie und halten das Spiel dann für billig. Umfärben, umbauen, eigene Silhouetten.
4. **Ein Satz Pitch.** Was ist das Spiel? Der Clip-Moment muss in 5 Sekunden verständlich sein.
5. Erst danach neue Stufen (U26 und folgende).

## Termine

- Bis 31.12.2026: autonom weiterbauen nach den Prioritäten oben.
- Mo 04.01.2027: automatischer Prüf-Durchgang (Bot-Durchlauf in Godot headless, 11 unabhängige Prüfer, Gesamturteil). Bericht unter `/mnt/project-files/factory-game/pruefung/`. Neue Stufen nach dem 04.01. erst, wenn der Bericht gelesen ist.
- Ziel 31.01.2027: Steam-Seite öffentlich (Christoph legt das Steamworks-Konto selbst an, siehe `docs/STEAM_ANLEITUNG.md`).

## Regeln

- Keine generative Bild-KI für Spiel-Inhalte, Kapselbild oder Trailer. Steam verlangt dafür seit Januar 2026 eine öffentliche Angabe; KI-geschriebener Code fällt nicht darunter.
- Christoph bleibt anonym: kein echter Name im Spiel, in Credits oder auf der Store-Seite, nur ein Studio-Name.
- Bilder und Videos für Werbung erst nach Storyboard-Freigabe durch Christoph.
- Kein Geld ausgeben ohne Christophs OK.
- Eigenes Spiel bleiben: Schedule I, Find the Needle und andere dienen nur als Vergleich, nichts übernehmen.
