# Export XLSX delle classifiche — design

Stato: draft per implementazione.
Data: 2026-05-27.

## Obiettivo

Permettere all'utente di scaricare in formato `.xlsx` i dati dell'ultimo
caricamento, sia come workbook completo (tutte le classi × tutte le materie),
sia come workbook ristretto a una singola coppia `(classe, materia)`.

Il file Excel deve contenere sia le classifiche aggregate (per titolo e per
editore) sia le righe grezze, così che l'utente possa rielaborare i dati in
proprio.

## Vincoli e ipotesi

- L'app mantiene **un solo `Caricamento`** alla volta (`Importer` cancella gli
  altri al termine di un import riuscito). L'export lavora sempre sull'unico
  snapshot corrente; non c'è multi-tenancy né scelta dello snapshot.
- I volumi sono piccoli (qualche migliaio di `RigaCapo`). Generazione
  sincrona, niente Solid Queue.
- L'app è single-user con basic auth in produzione — niente permessi
  granulari, niente rate limiting.
- L'auth basic (`ApplicationController`) si applica anche all'endpoint
  XLSX, ereditata dal `ApplicationController`.

## Dipendenze

Aggiungere al `Gemfile`:

```ruby
gem "caxlsx"
gem "caxlsx_rails"
```

`caxlsx` produce i workbook, `caxlsx_rails` registra il mime type `:xlsx` e
il renderer ERB-style — usiamo principalmente il primo, ma `:xlsx` registrato
è comodo per il `Content-Type` di `send_data`.

## Architettura

### Service object

Nuovo file `app/services/classifiche_xlsx.rb`:

```ruby
class ClassificheXlsx
  def initialize(classe: nil, materia: nil)
    @classe  = classe          # Integer 1..5, opzionale
    @materia = materia         # Materia, opzionale
  end

  def call
    # ritorna un Caxlsx::Package
  end

  def filename
    # ritorna la stringa filename suggerita
  end

  # private
  # - coppie(): elenca le (classe, materia) da iterare (filtrate o complete)
  # - foglio_titoli(wb)
  # - foglio_editori(wb)
  # - foglio_righe(wb)
  # - righe_grezze_scope(): RigaCapo scope, opzionalmente filtrato
end
```

Riusa le query esistenti per evitare di riscrivere logiche di aggregazione:

- `ClassificaQuery.new(classe:, materia:).righe` → righe del foglio
  "Classifiche titoli" per quella coppia.
- `ClassificaEditoreQuery.new(classe:, materia:).righe` → righe del foglio
  "Classifiche editori".

Per le **righe grezze** si usa direttamente `RigaCapo` con `includes(:materia)`,
filtrato come segue:

- modalità completa: nessun filtro (tutte le righe del caricamento corrente,
  che è anche l'unico).
- modalità singola: `where(classe: @classe, materia: @materia)`.

Per l'elenco delle coppie da iterare nei fogli aggregati:

- modalità completa: per ogni classe 1..5, le `Materia` che hanno almeno una
  riga con `sezioni > 0` per quella classe (stessa logica usata in
  `ClassificheController#show`).
- modalità singola: solo `[(@classe, @materia)]`.

### Controller

Nuovo `app/controllers/esportazioni_controller.rb`:

```ruby
class EsportazioniController < ApplicationController
  def show
    classe  = params[:classe].presence&.to_i
    materia = Materia.find(params[:materia_id]) if params[:materia_id].present?
    return redirect_to(new_caricamento_path) if RigaCapo.none?

    service = ClassificheXlsx.new(classe: classe, materia: materia)
    send_data service.call.to_stream.read,
              filename: service.filename,
              type: Mime[:xlsx],
              disposition: "attachment"
  end
end
```

`classe` deve essere `1..5`: se fuori range, ignora il filtro (oppure 404 —
vedi sezione errori).

### Routes

In `config/routes.rb`:

```ruby
resource :esportazione, only: :show, defaults: { format: :xlsx }
```

URL generato: `/esportazione.xlsx`, con eventuali query param `classe` e
`materia_id`. Path helper: `esportazione_path(classe: 1, materia_id: 7)`.

### UI

**Bottone globale** in `app/views/classifiche/show.html.erb`:

- nel box "ultimo caricamento" della sidebar (`<aside>`), aggiungere sotto a
  "Sostituisci file →" un link `Scarica XLSX ↓` verso
  `esportazione_path`.
- nel fallback mobile (`<div class="lg:hidden ...">`) aggiungere lo stesso
  link accanto a "Sostituisci file →".

**Bottone per classifica** in `app/views/classifiche/_classifica.html.erb`:

- dentro la `<summary>`, nella `<span>` con i bottoni demote/promote (riga
  31–58), aggiungere un piccolo link `Esporta` (icona freccia-giù o simile)
  che punta a `esportazione_path(classe: classe, materia_id: materia.id)`.

Niente Turbo/Stimulus: è un normale `link_to` con `target: "_blank"` o
download nativo (il browser scarica perché `Content-Disposition: attachment`).

## Struttura del workbook

Il workbook ha **sempre 3 fogli**, anche in modalità singola (così la
struttura del file è prevedibile).

### Foglio 1 — "Classifiche titoli"

| Colonna | Tipo | Fonte |
|---|---|---|
| Classe | Integer | iterazione |
| Materia codice | Integer | `materia.codice` |
| Materia | String | `materia.nome` |
| Posizione | Integer | indice 1-based dentro la coppia (classe, materia) |
| ISBN | String | `ClassificaQuery` |
| Titolo | String | `ClassificaQuery` |
| Autore | String | `ClassificaQuery` |
| Editore | String | `ClassificaQuery` |
| Sezioni | Integer | `ClassificaQuery` |
| Alunni | Integer | `ClassificaQuery` |
| Quota | Float (%) | `ClassificaQuery` — formattata `0.0%` (cella numerica con valore `quota/100`) |

Ordine righe: per ogni coppia (classe, materia) — iterate classe asc poi
`Materia.ordinate` — righe ordinate per `Sezioni` desc (l'ordinamento è già
quello restituito dalla query).

### Foglio 2 — "Classifiche editori"

| Colonna | Tipo |
|---|---|
| Classe | Integer |
| Materia codice | Integer |
| Materia | String |
| Posizione | Integer |
| Editore | String |
| Sezioni | Integer |
| Alunni | Integer |
| Titoli | Integer (numero di ISBN distinti per editore in quella materia) |
| Quota | Float (%) — formattata `0.0%` |

### Foglio 3 — "Righe grezze"

| Colonna | Fonte |
|---|---|
| Classe | `riga.classe` |
| Materia codice | `riga.materia.codice` |
| Materia | `riga.materia.nome` |
| ISBN | `riga.isbn` |
| Titolo | `riga.titolo` |
| Autore | `riga.autore` |
| Editore codice | `riga.editore_codice` |
| Editore | `riga.editore` |
| Sezioni | `riga.sezioni` |
| Alunni | `riga.alunni` |
| Anno | `riga.anno` |
| Tipo libro | `riga.tipo_libro` |
| Flag A | `riga.flag_a` |
| Flag B | `riga.flag_b` |
| Flag D | `riga.flag_d` |
| Scorrimento | `riga.scorrimento` (boolean → "sì"/"no") |

Ordine: `materia.ordine, classe, isbn` (deterministico per facilitare diff
tra export).

### Formattazione

- Prima riga di ogni foglio: bold + sfondo grigio chiaro.
- `freeze_rows: 1` per ogni foglio.
- Colonne autosize (`column_widths` in caxlsx con valore `nil` per
  autosize, applicato a tutte le colonne dopo aver aggiunto le righe).
- Celle Quota numeriche con `num_fmt` `'0.0%'`.
- Nessun colore, nessun bordo, nessuna formula. Niente conditional formatting.

## Filename

- Workbook completo: `classifiche_<basename>_<YYYYMMDD>.xlsx`
  - `basename` = `File.basename(@ultimo.filename, ".*")`, sanitizzato a
    `[a-zA-Z0-9_-]` (sostituire altro con `_`).
- Workbook filtrato: `classifica_C<classe>_<materia_codice>_<YYYYMMDD>.xlsx`.

Esempi:
- `classifiche_capo_2025_20260527.xlsx`
- `classifica_C1_31_20260527.xlsx`

## Errori e casi limite

- **`RigaCapo.none?` (nessun caricamento).** Il controller redirige a
  `new_caricamento_path` con `notice: "Carica prima un file."`.
- **Param parziali.** Il controller attiva la modalità singola **solo se
  entrambi** `classe` e `materia_id` sono presenti e validi. Se uno solo è
  presente, ignora entrambi e produce il workbook completo. L'UI non produce
  mai un solo param: questa è una salvaguardia.
- **`params[:classe]` non in `1..5`.** Trattato come "classe assente" →
  workbook completo (mai 4xx; comportamento permissivo coerente con
  single-user).
- **`params[:materia_id]` con ID inesistente.** `Materia.find` solleva
  `ActiveRecord::RecordNotFound` → 404, gestito da Rails. Sentry ignora già
  `RecordNotFound` (vedi `config/initializers/sentry.rb`).
- **Coppia (classe, materia) senza righe `sezioni > 0`.** Il workbook
  filtrato avrà fogli vuoti (solo header). Non è un errore.
- **Editore `NULL` / vuoto.** `ClassificaEditoreQuery` raggruppa anche
  `editore = nil`; nel foglio appare come stringa vuota. Accettabile.

## Test

### `test/services/classifiche_xlsx_test.rb`

Carica una fixture (riusa `sample_capo.txt` via `CaricamentoCapo::Importer`)
e verifica:

- modalità completa:
  - `package.workbook.worksheets.map(&:name)` == `["Classifiche titoli",
    "Classifiche editori", "Righe grezze"]`
  - header del primo foglio è quello atteso
  - numero di righe del foglio "Righe grezze" == `RigaCapo.count`
  - all'interno di una coppia, le righe sono in ordine `Sezioni DESC` e
    `Posizione` è 1-based progressivo
  - somma delle quote dentro una coppia ≈ 1.0 (entro tolleranza per
    arrotondamento)
- modalità filtrata (`classe: 1, materia: <una con dati>`):
  - i tre fogli contengono solo righe con quella `(classe, materia)`
  - se la coppia non ha righe `sezioni > 0`, i fogli titoli/editori hanno solo
    l'header

### `test/controllers/esportazioni_controller_test.rb`

- GET `/esportazione.xlsx` con DB vuoto → redirect a `new_caricamento_path`.
- GET `/esportazione.xlsx` con dati → 200, `Content-Type` =
  `application/vnd.openxmlformats-officedocument.spreadsheetml.sheet`,
  `Content-Disposition` contiene `attachment` e un filename del tipo
  `classifiche_*.xlsx`.
- GET `/esportazione.xlsx?classe=1&materia_id=<id>` → 200, filename
  `classifica_C1_<codice>_*.xlsx`.
- GET con `materia_id` inesistente → 404.

Ispezione dei contenuti negli unit test del service (non nel controller test):
i controller test verificano solo il transport.

## Out of scope

- Generazione asincrona via Solid Queue.
- Export di un singolo editore o di tagli diversi (per autore, per anno…).
- Stili avanzati (conditional formatting, grafici, header colorati, immagini).
- Localizzazione delle date Excel in italiano (la data è solo nel filename,
  non in celle).
- Multi-snapshot: l'export riguarda sempre l'unico `Caricamento` esistente.
- Reverse import da XLSX a `RigaCapo`.

## File interessati

Nuovi:
- `app/services/classifiche_xlsx.rb`
- `app/controllers/esportazioni_controller.rb`
- `test/services/classifiche_xlsx_test.rb`
- `test/controllers/esportazioni_controller_test.rb`

Modificati:
- `Gemfile`, `Gemfile.lock`
- `config/routes.rb`
- `app/views/classifiche/show.html.erb` (link sidebar + fallback mobile)
- `app/views/classifiche/_classifica.html.erb` (link nella summary)
