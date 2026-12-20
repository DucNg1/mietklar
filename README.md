# Mietklar: Mietrecht-RAG mit Evaluation

Ein Frage-Antwort-System zum deutschen Wohnraummietrecht (§§ 535–580a BGB).
Es beantwortet Fragen in Alltagssprache, **belegt jede Aussage mit dem Paragraphen**
und lehnt Fragen ab, die das Mietrecht nicht beantwortet.
Die Oberfläche gibt es auf Deutsch und Englisch: Über den Sprachschalter (`?locale=en`)
wechselt auch die Sprache der Antworten; zitiert wird weiterhin als [§ 551 BGB].
Wie gut das gelingt, wird mit einem eigenen Eval-Set **gemessen**, nicht geschätzt.

> 🎬 _Hier ein GIF oder einen Link zur Live-Demo einfügen._

## Warum dieses Projekt?

Viele RAG-Demos zeigen, dass ein System „irgendwie“ antwortet. Dieses Projekt zeigt,
**ob** es richtig antwortet: Jede Änderung (Chunking, Suche, Prompt) wird gegen
ein festes Set von Testfragen gemessen.

## Architektur

```mermaid
flowchart LR
    A[BGB-XML<br/>gesetze-im-internet.de] --> B[Parser<br/>§§ 535–580a]
    B --> C[Chunker<br/>paragraph / fixed]
    C --> D[Embeddings<br/>ruby_llm]
    D --> E[(Postgres<br/>+ pgvector)]
    Q[Frage] --> R[Retriever<br/>Top-k Kosinus]
    E --> R
    R --> L[LLM<br/>nur aus Auszügen,<br/>mit Zitaten]
    L --> O[Antwort + Quellen]
    S[eval/questions.yml] --> V[Eval-Runner<br/>Hit@k · MRR · Ablehnung · Judge]
    R --> V
    L --> V
```

## Tech-Stack

- **Ruby on Rails** (Web-App, Rake-Tasks, Minitest)
- **PostgreSQL + pgvector** mit HNSW-Index, angebunden über `neighbor`
- **ruby_llm** für Embeddings und Chat (OpenAI, Anthropic …)
- **Docker Compose** für die Datenbank, **GitHub Actions** für die CI

## Schnellstart

```bash
cp .env.example .env               # OPENAI_API_KEY eintragen
docker compose up -d               # Postgres mit pgvector (Port 5433)
bin/rails db:create db:migrate
bin/rails rag:ingest               # BGB laden, chunken, Embeddings erzeugen
bin/rails rag:ask Q="Wie hoch darf die Kaution sein?"
bin/dev                            # http://localhost:3000
```

## Evaluation

Das Eval-Set liegt in [`eval/questions.yml`](eval/questions.yml): Fragen in Alltagssprache,
jeweils mit dem richtigen Paragraphen und einer Referenzantwort, dazu Fragen außerhalb
des Mietrechts, bei denen das System ablehnen soll.

```bash
bin/rails eval:retrieval            # nur Suche messen (günstig)
bin/rails eval:full                 # + Antworten und Ablehnungen
JUDGE=1 bin/rails eval:full         # + LLM-as-judge
STRATEGY=fixed K=3 bin/rails eval:retrieval   # Varianten vergleichen
SEARCH=hybrid bin/rails eval:retrieval        # Vektor- + Volltextsuche (RRF)
RERANK=1 bin/rails eval:retrieval             # LLM sortiert die Top-30 neu
```

| Metrik | Bedeutung |
|---|---|
| **Hit@k** | Anteil der Fragen, bei denen der richtige § unter den Top-k-Treffern ist |
| **MRR** | Wie weit oben steht der richtige §? (1 = immer auf Platz 1) |
| **Ablehnung korrekt** | Anteil der fachfremden Fragen, die das System ablehnt |
| **Faithfulness** | Ist jede Aussage durch die abgerufenen Auszüge gedeckt? (LLM-Judge) |
| **Correctness** | Stimmt die Antwort mit der Referenzantwort überein? (LLM-Judge) |

Jeder Lauf speichert die Details unter `eval/results/`.

### Ergebnisse

| Variante | Hit@5 | MRR | Ablehnung korrekt | Faithfulness | Correctness | Ø Latenz (s) |
|---|---|---|---|---|---|---|
| Baseline: paragraph, k=5 | 0.87 | 0.68 | 1.00 | 1.00 | 0.91 | 3.06 |
| fixed (500 Zeichen), k=5 (nur Retrieval) | 0.85 | 0.72 | – | – | – | 0.24 |
| paragraph + Hybrid Search (RRF), k=5 (nur Retrieval) | 0.63 | 0.46 | – | – | – | 0.27 |
| fixed + Hybrid Search (RRF), k=5 (nur Retrieval) | 0.67 | 0.51 | – | – | – | 0.26 |
| paragraph + Reranker (LLM, Top-30), k=5 | 1.00 | 0.99 | 1.00 | 1.00 | 0.97 | 6.29 |
| paragraph + Reranker, k=5, **90 Fragen** inkl. schwerer Fragen | 1.00 | 0.99 | 1.00 | 1.00 | 0.97 | 6.32 |

Stand 2026-12-19, 68 Fragen (60 beantwortbar, 8 fachfremd); nur die letzte Zeile nutzt das erweiterte Set mit 90 Fragen (siehe unten). Antworten und Judge: Standardmodell von RubyLLM (`gpt-6.1-sol`), Embeddings `text-embedding-3-small`. Faithfulness und Correctness beziehen sich nur auf die 53 beantworteten Fragen; 7 beantwortbare Fragen (11,7 %) wurden fälschlich abgelehnt, alle, weil der richtige Paragraph nicht unter den Top-5 war. Da dasselbe Modell antwortet und bewertet, sind die Judge-Werte eher optimistisch.

Hybrid Search (Volltext mit deutschem Stemming + Vektoren, Reciprocal Rank Fusion) ist hier
deutlich schlechter als reine Vektorsuche: Die Fragen sind umgangssprachlich, das Gesetz
fachsprachlich („Eigenbedarf“ steht nicht in § 573, „Boiler“ nicht in § 536a). Die
Volltextsuche trifft deshalb vor allem Allerweltswörter, und RRF gewichtet dieses Rauschen
gleich stark wie die Vektorsuche (16 Fragen verloren, 2 gewonnen). Ohne den Filter für
häufige Begriffe: Hit@5 0.67, MRR 0.49. Standard bleibt daher `RAG_SEARCH=vector`.

Der Reranker (`RERANK=1`) setzt dort an, wo die Vektorsuche schwach war: Der richtige
Paragraph lag bei allen 60 beantwortbaren Fragen schon unter den Top-30, aber oft nicht
vorn. Ein LLM ordnet diese 30 Kandidaten neu; danach steht er bei 59 von 60 Fragen auf
Platz 1. Fälschliche Ablehnungen sinken von 7 auf 1 (`moebliertes-zimmer`), Correctness
steigt von 0.91 auf 0.97 (57 von 59). Der Preis: ein zusätzlicher LLM-Aufruf mit ~30
Auszügen pro Frage, die Latenz verdoppelt sich etwa (3.1 → 6.3 s). Weil dasselbe Modell
sortiert, antwortet und bewertet, gilt der Hinweis zu optimistischen Judge-Werten erst recht.

**Schwerere Fragen (22 zusätzliche, Kategorien im Eval-Set).** Weil das Standard-Set mit
Reranker gesättigt war, testen sie Fragen mit mehreren nötigen Paragraphen (`requires_all`:
Treffer nur, wenn alle in den Top-5 sind), falschen Annahmen, Ausnahmen und fachfremden
Themen nah am Mietrecht. Die Eval weist jede Kategorie separat aus:

| Kategorie | Fragen | Hit@5 ohne → mit Reranker | Ablehnung korrekt | Correctness (Judge) |
|---|---|---|---|---|
| multi_paragraph | 5 | 0.60 → 1.00 | – | 1.00 |
| false_premise | 5 | 0.80 → 1.00 | – | 0.80 |
| edge_case | 7 | 0.86 → 1.00 | – | 1.00 |
| out_of_scope_hard | 5 | – | 1.00 | – |

Auch diese Fragen löst das System fast vollständig; die Retrieval-Metriken sind damit auf
diesem Set ausgereizt. Eine manuelle Durchsicht der 22 Antworten zeigt Schwächen, die der
Judge nicht erkennt: Die Antwort zur Kündigung per E-Mail nennt nur den Formfehler, nicht
die Begründungspflicht, und wird trotzdem als korrekt gewertet; die Antwort zur
Modernisierungsumlage beginnt sachlich falsch mit „Nach dem Auszug …“, bemängelt wird nur
die fehlende Kappungsgrenze. Außerdem wechselt die Anrede zwischen „Sie“ und „du“.
Nächster Hebel ist daher die Antwortqualität (Prompt) und ein unabhängiger Judge.

## Projektstruktur

```
app/services/ingest/       BGB laden, parsen, chunken
app/services/embedder.rb   Embeddings in Batches
app/services/retriever.rb  Vektorsuche (pgvector), optional hybrid mit Volltext (RRF)
app/services/reranker.rb   LLM sortiert die Suchtreffer neu (RAG_RERANK=1)
app/services/answerer.rb   Antwort mit Zitaten oder Ablehnung
app/services/evaluation/   Metriken, LLM-Judge, Eval-Runner
config/locales/            Oberflächentexte Deutsch (de) und Englisch (en)
eval/questions.yml         Eval-Set
lib/tasks/                 rag:ingest, rag:ask, eval:retrieval, eval:full
```

## Roadmap

- [x] Eval-Set erweitern (jetzt 90 Fragen, davon 22 schwere)
- [x] Chunking-Strategien vergleichen (paragraph vs. fixed)
- [x] Hybrid Search: Postgres-Volltextsuche + Vektoren, Reciprocal Rank Fusion
- [x] Reranker
- [x] Englische Oberfläche mit Sprachschalter
- [ ] Antwortqualität verbessern (Prompt, einheitliche Anrede) und unabhängiger Judge
- [ ] Query Rewriting (Alltagssprache → juristische Begriffe)
- [ ] Retrieval-Eval in GitHub Actions bei jedem Pull Request
- [ ] Deployment + Live-Demo

## Was nicht funktioniert hat

- **Hybrid Search** (Volltext + Vektoren mit RRF) senkte Hit@5 von 0.87 auf 0.63: Die
  Fragen sind umgangssprachlich, das Gesetz fachsprachlich, die Volltextsuche trifft daher
  vor allem Allerweltswörter. Ohne den Filter für häufige Begriffe ist es kaum besser (0.67).
  Standard bleibt `RAG_SEARCH=vector`, Details unter [Ergebnisse](#ergebnisse).
- **Fixed Chunking** (500 Zeichen) verbessert MRR leicht (0.68 → 0.72), senkt aber Hit@5
  (0.87 → 0.85). Standard bleibt `RAG_CHUNK_STRATEGY=paragraph`.
- **Der LLM-Judge** übersieht inhaltliche Schwächen, die eine manuelle Durchsicht findet
  (siehe schwerere Fragen); seine Werte sind eher optimistisch.

## Hinweis

Lernprojekt, **keine Rechtsberatung**. Gesetzestexte: [gesetze-im-internet.de](https://www.gesetze-im-internet.de/bgb/),
als amtliche Werke gemeinfrei (§ 5 UrhG).
