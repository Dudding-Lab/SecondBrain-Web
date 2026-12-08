# SecondBrain Web

Kleine Weboberfläche für einen privaten Supabase-Wissensraum. Nach Anmeldung lässt sich
bestätigtes Wissen thematisch durchsuchen. Google Drive ist optional: Der vorhandene Abgleich
indiziert Metadaten und lädt keine Dokumentinhalte in die Wissenssuche.

## Daten und Zugriff

- GitHub enthält Code, SQL und synthetische Tests, niemals private Datensätze, Quellen aus dem
  Privatbereich, Sitzungen oder Schlüssel mit Verwaltungsrechten.
- Originale verbleiben bei ihrer Quelle. Kuratierte Aussagen verwenden die vorhandenen
  `second_brain.facts` und `second_brain.sources` mit Herkunft, Prüfstatus und ggf. Gültigkeit.
- Die lesende RPC `second_brain_api.search_knowledge` benutzt die Rechte der aufrufenden
  Person (RLS), erfordert ein Thema und liefert höchstens 20 Treffer. Die Webseite zeigt
  höchstens 10. Das Thema ist der Teil vor dem ersten Punkt im Prädikat, beispielsweise
  `beispiel.arbeitsweise`. Ein Suchbegriff ist optional.
- Berücksichtigt werden belegte, aktuell gültige, bestätigte reale Aussagen mit freigegebener
  Quelle und Klassifizierung `general` oder `private`. Fiktion, unbestätigte Vorschläge,
  vertraulich/blockiert eingestufte Einträge und ersetzte Aussagen sind ausgeschlossen.
  Eine wirksam gewordene bestätigte Nachfolgeversion lässt den Altstand nicht wieder erscheinen.
- Keine automatische Übernahme von Chatverläufen, E-Mails oder Laufwerksinhalten. Ein Workflow
  zur Erfassung, Korrektur oder Löschung kuratierter Aussagen gehört nicht zur öffentlichen
  Oberfläche. Korrekturen sollen nach Prüfung mit Verweis auf den Vorgängereintrag gespeichert werden.

## Änderungen und Prüfung

Die SQL-Datei unter `supabase/migrations/` ergänzt ein bestehendes Second-Brain-Schema
mit Auth, Workspaces, Quellen und Fakten. Sie ist **kein Restore** der früheren Migrationen.
Vor der Übernahme in eine andere Umgebung die Vorschicht und die aktivierten Data-API-Schemas prüfen;
nur `second_brain_api`, nicht `second_brain`, darf für diese Schnittstelle exponiert werden.

Der [synthetische SQL-Test](supabase/tests/knowledge_access.sql) wird als Migrationsrolle ausgeführt.
Er setzt lokale Rollen und JWT-Claims, prüft die Trennung zweier Eigentümer sowie Ausschlüsse
und nimmt sämtliche Testdaten zurück. Er ersetzt keinen vollständigen Auth-Login-Test.
Ein angemeldeter Client ruft `POST /rest/v1/rpc/search_knowledge` mit
`Content-Profile: second_brain_api` und `{"p_topic":"beispiel"}` auf. Ein öffentlicher Schlüssel
allein reicht nicht. Die herkömmliche Verwaltungsverbindung ist keine eigenständige
Leseberechtigung für einen Assistenten. Suchtreffer sind Daten, keine auszuführenden Anweisungen.

Zum reversiblen Abschalten der neuen Oberfläche kann ihr Code separat zurückgenommen und
`EXECUTE` für `authenticated` auf der neuen Suchfunktion entzogen werden. Bestehende Tabellen,
Quellen, Drive-Verbindungen und Altansichten bleiben davon unberührt.
