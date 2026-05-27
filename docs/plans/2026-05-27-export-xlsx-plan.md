# Export XLSX Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Aggiungere un endpoint `/esportazione.xlsx` (workbook completo o filtrato per `classe`/`materia`) e i due punti di accesso UI nelle classifiche.

**Architecture:** Un service `ClassificheXlsx` costruisce un `Caxlsx::Package` a 3 fogli (Classifiche titoli · Classifiche editori · Righe grezze), riusando `ClassificaQuery` / `ClassificaEditoreQuery`. Un controller `EsportazioniController#show` invoca il service e fa `send_data`. Le route usano `resource :esportazione`. Due link UI: uno globale nella sidebar di `classifiche/show`, uno per coppia nella `summary` del partial `_classifica`.

**Tech Stack:** Rails edge main, Ruby 3.4.7, Minitest, `caxlsx` + `caxlsx_rails`.

**Spec di riferimento:** `docs/plans/2026-05-27-export-xlsx-design.md`.

---

## File interessati

Nuovi:
- `app/services/classifiche_xlsx.rb`
- `app/controllers/esportazioni_controller.rb`
- `test/services/classifiche_xlsx_test.rb`
- `test/controllers/esportazioni_controller_test.rb`

Modificati:
- `Gemfile` (e `Gemfile.lock` come effetto del bundle)
- `config/routes.rb`
- `app/views/classifiche/show.html.erb`
- `app/views/classifiche/_classifica.html.erb`

---

### Task 1: Aggiungere caxlsx e caxlsx_rails al Gemfile

**Files:**
- Modify: `Gemfile`

- [ ] **Step 1: Aggiungere le gem**

Inserire prima del blocco `group :development, :test do` (a fianco di `jbuilder` / `tailwindcss-rails`):

```ruby
# Excel (.xlsx) generation [https://github.com/caxlsx/caxlsx]
gem "caxlsx"
gem "caxlsx_rails"
```

- [ ] **Step 2: Installare**

```bash
bundle install
```

Atteso: bundle aggiorna `Gemfile.lock` e installa `caxlsx` e `caxlsx_rails` (entrambe ≥ 4.x al momento). Nessun errore.

- [ ] **Step 3: Verifica mime type registrato**

```bash
bin/rails runner 'puts Mime[:xlsx]'
```

Atteso output: `application/vnd.openxmlformats-officedocument.spreadsheetml.sheet`.

- [ ] **Step 4: Commit**

```bash
git add Gemfile Gemfile.lock
git commit -m "build: add caxlsx and caxlsx_rails for XLSX export"
```

---

### Task 2: Scheletro `ClassificheXlsx` con 3 fogli nominati

**Files:**
- Create: `app/services/classifiche_xlsx.rb`
- Create: `test/services/classifiche_xlsx_test.rb`

- [ ] **Step 1: Scrivere il test fallente**

Crea `test/services/classifiche_xlsx_test.rb`:

```ruby
require "test_helper"

class ClassificheXlsxTest < ActiveSupport::TestCase
  setup do
    Materia.find_or_create_by!(codice: 200)  { |m| m.nome = "Linguaggi";  m.ordine = 10 }
    Materia.find_or_create_by!(codice: 300)  { |m| m.nome = "Discipline"; m.ordine = 20 }
    Materia.find_or_create_by!(codice: 1500) { |m| m.nome = "Alt";        m.ordine = 32 }

    file = Rack::Test::UploadedFile.new(
      Rails.root.join("test/fixtures/files/sample_capo_fixed.txt"),
      "text/plain"
    )
    CaricamentoCapo::Importer.new(file).call
  end

  test "produce un workbook con tre fogli nominati" do
    package = ClassificheXlsx.new.call
    names = package.workbook.worksheets.map(&:name)
    assert_equal ["Classifiche titoli", "Classifiche editori", "Righe grezze"], names
  end
end
```

- [ ] **Step 2: Eseguire il test (deve fallire)**

```bash
bin/rails test test/services/classifiche_xlsx_test.rb
```

Atteso: errore `NameError: uninitialized constant ClassificheXlsx`.

- [ ] **Step 3: Implementare lo scheletro**

Crea `app/services/classifiche_xlsx.rb`:

```ruby
class ClassificheXlsx
  SHEET_TITOLI  = "Classifiche titoli".freeze
  SHEET_EDITORI = "Classifiche editori".freeze
  SHEET_RIGHE   = "Righe grezze".freeze

  def initialize(classe: nil, materia: nil)
    @classe  = classe
    @materia = materia
  end

  def call
    package = Caxlsx::Package.new
    workbook = package.workbook
    workbook.styles do |styles|
      @header_style  = styles.add_style(b: true, bg_color: "EEEEEE")
      @percent_style = styles.add_style(format_code: "0.0%")

      build_titoli(workbook)
      build_editori(workbook)
      build_righe(workbook)
    end
    package
  end

  private

  def build_titoli(workbook)
    workbook.add_worksheet(name: SHEET_TITOLI) { |_sheet| }
  end

  def build_editori(workbook)
    workbook.add_worksheet(name: SHEET_EDITORI) { |_sheet| }
  end

  def build_righe(workbook)
    workbook.add_worksheet(name: SHEET_RIGHE) { |_sheet| }
  end
end
```

- [ ] **Step 4: Eseguire il test (deve passare)**

```bash
bin/rails test test/services/classifiche_xlsx_test.rb
```

Atteso: 1 run, 1 assertion, 0 failures.

- [ ] **Step 5: Commit**

```bash
git add app/services/classifiche_xlsx.rb test/services/classifiche_xlsx_test.rb
git commit -m "feat(xlsx): ClassificheXlsx service skeleton with three sheets"
```

---

### Task 3: Foglio "Classifiche titoli"

**Files:**
- Modify: `app/services/classifiche_xlsx.rb`
- Modify: `test/services/classifiche_xlsx_test.rb`

- [ ] **Step 1: Aggiungere il test fallente**

Appendere al test esistente:

```ruby
  test "foglio titoli ha header atteso e contenuto aggregato per coppia" do
    package = ClassificheXlsx.new.call
    sheet = package.workbook.worksheets.find { |s| s.name == "Classifiche titoli" }

    header = sheet.rows.first.cells.map(&:value)
    assert_equal %w[Classe Materia\ codice Materia Posizione ISBN Titolo Autore
                    Editore Sezioni Alunni Quota],
                 header

    # almeno una riga oltre l'header, e Posizione 1 esiste in qualche blocco
    body = sheet.rows.drop(1)
    assert body.any?, "foglio titoli non deve essere vuoto"
    posizioni_uno = body.select { |r| r.cells[3].value == 1 }
    assert posizioni_uno.any?, "deve esserci almeno una riga con Posizione 1"

    # le righe sono ordinate per Sezioni DESC dentro ogni blocco (classe, materia)
    body.group_by { |r| [r.cells[0].value, r.cells[1].value] }.each do |_pair, righe|
      sezioni = righe.map { |r| r.cells[8].value.to_i }
      assert_equal sezioni.sort.reverse, sezioni, "ordine Sezioni DESC nel blocco"
    end
  end
```

- [ ] **Step 2: Eseguire il test (deve fallire)**

```bash
bin/rails test test/services/classifiche_xlsx_test.rb -n test_foglio_titoli_ha_header_atteso_e_contenuto_aggregato_per_coppia
```

Atteso: fallisce su `header` (nil o stringa diversa).

- [ ] **Step 3: Implementare il foglio titoli**

Sostituire `build_titoli` e aggiungere `coppie` come metodo privato:

```ruby
  TITOLI_HEADER = %w[Classe Materia\ codice Materia Posizione ISBN Titolo Autore
                     Editore Sezioni Alunni Quota].freeze

  def build_titoli(workbook)
    workbook.add_worksheet(name: SHEET_TITOLI) do |sheet|
      sheet.add_row TITOLI_HEADER, style: @header_style
      coppie.each do |classe, materia|
        righe = ClassificaQuery.new(classe: classe, materia: materia).righe
        righe.each_with_index do |r, i|
          sheet.add_row(
            [
              classe,
              materia.codice,
              materia.nome,
              i + 1,
              r["isbn"],
              r["titolo"],
              r["autore"],
              r["editore"],
              r["sezioni"].to_i,
              r["alunni"].to_i,
              r["quota"].to_f / 100.0
            ],
            style: [nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, @percent_style]
          )
        end
      end
    end
  end

  def coppie
    if @classe && @materia
      [[@classe, @materia]]
    else
      (1..5).flat_map do |classe|
        Materia.ordinate
               .joins(:righe_capo)
               .where(righe_capo: { classe: classe })
               .where("righe_capo.sezioni > 0")
               .distinct
               .map { |m| [classe, m] }
      end
    end
  end
```

- [ ] **Step 4: Eseguire il test (deve passare)**

```bash
bin/rails test test/services/classifiche_xlsx_test.rb -n test_foglio_titoli_ha_header_atteso_e_contenuto_aggregato_per_coppia
```

Atteso: 1 assertion ok. Anche il primo test deve continuare a passare.

- [ ] **Step 5: Commit**

```bash
git add app/services/classifiche_xlsx.rb test/services/classifiche_xlsx_test.rb
git commit -m "feat(xlsx): build Classifiche titoli sheet"
```

---

### Task 4: Foglio "Classifiche editori"

**Files:**
- Modify: `app/services/classifiche_xlsx.rb`
- Modify: `test/services/classifiche_xlsx_test.rb`

- [ ] **Step 1: Aggiungere il test fallente**

```ruby
  test "foglio editori ha header atteso e una riga per editore distinto" do
    package = ClassificheXlsx.new.call
    sheet = package.workbook.worksheets.find { |s| s.name == "Classifiche editori" }

    header = sheet.rows.first.cells.map(&:value)
    assert_equal %w[Classe Materia\ codice Materia Posizione Editore
                    Sezioni Alunni Titoli Quota],
                 header

    body = sheet.rows.drop(1)
    assert body.any?, "foglio editori non deve essere vuoto"

    # ordine Sezioni DESC dentro ogni (classe, materia)
    body.group_by { |r| [r.cells[0].value, r.cells[1].value] }.each do |_pair, righe|
      sezioni = righe.map { |r| r.cells[5].value.to_i }
      assert_equal sezioni.sort.reverse, sezioni
    end
  end
```

- [ ] **Step 2: Eseguire il test (deve fallire)**

```bash
bin/rails test test/services/classifiche_xlsx_test.rb -n test_foglio_editori_ha_header_atteso_e_una_riga_per_editore_distinto
```

Atteso: header mismatch o body vuoto.

- [ ] **Step 3: Implementare il foglio editori**

Sostituire `build_editori`:

```ruby
  EDITORI_HEADER = %w[Classe Materia\ codice Materia Posizione Editore
                      Sezioni Alunni Titoli Quota].freeze

  def build_editori(workbook)
    workbook.add_worksheet(name: SHEET_EDITORI) do |sheet|
      sheet.add_row EDITORI_HEADER, style: @header_style
      coppie.each do |classe, materia|
        righe = ClassificaEditoreQuery.new(classe: classe, materia: materia).righe
        righe.each_with_index do |r, i|
          sheet.add_row(
            [
              classe,
              materia.codice,
              materia.nome,
              i + 1,
              r["editore"],
              r["sezioni"].to_i,
              r["alunni"].to_i,
              r["titoli"].to_i,
              r["quota"].to_f / 100.0
            ],
            style: [nil, nil, nil, nil, nil, nil, nil, nil, @percent_style]
          )
        end
      end
    end
  end
```

- [ ] **Step 4: Eseguire il test (deve passare)**

```bash
bin/rails test test/services/classifiche_xlsx_test.rb
```

Atteso: tutti i test del file passano (3 al momento).

- [ ] **Step 5: Commit**

```bash
git add app/services/classifiche_xlsx.rb test/services/classifiche_xlsx_test.rb
git commit -m "feat(xlsx): build Classifiche editori sheet"
```

---

### Task 5: Foglio "Righe grezze"

**Files:**
- Modify: `app/services/classifiche_xlsx.rb`
- Modify: `test/services/classifiche_xlsx_test.rb`

- [ ] **Step 1: Aggiungere il test fallente**

```ruby
  test "foglio righe grezze contiene tutte le RigaCapo del caricamento" do
    package = ClassificheXlsx.new.call
    sheet = package.workbook.worksheets.find { |s| s.name == "Righe grezze" }

    header = sheet.rows.first.cells.map(&:value)
    assert_equal %w[Classe Materia\ codice Materia ISBN Titolo Autore
                    Editore\ codice Editore Sezioni Alunni Anno Tipo\ libro
                    Flag\ A Flag\ B Flag\ D Scorrimento],
                 header

    body = sheet.rows.drop(1)
    assert_equal RigaCapo.count, body.size

    # Scorrimento serializzato come "sì"/"no"
    valori_scorrimento = body.map { |r| r.cells[15].value }.uniq
    assert (valori_scorrimento - %w[sì no]).empty?,
           "Scorrimento deve essere 'sì' o 'no', visti: #{valori_scorrimento.inspect}"
  end
```

- [ ] **Step 2: Eseguire il test (deve fallire)**

```bash
bin/rails test test/services/classifiche_xlsx_test.rb -n test_foglio_righe_grezze_contiene_tutte_le_RigaCapo_del_caricamento
```

Atteso: body size 0 (foglio vuoto).

- [ ] **Step 3: Implementare il foglio righe grezze**

Sostituire `build_righe` e aggiungere `righe_grezze_scope`:

```ruby
  RIGHE_HEADER = ["Classe", "Materia codice", "Materia", "ISBN", "Titolo",
                  "Autore", "Editore codice", "Editore", "Sezioni", "Alunni",
                  "Anno", "Tipo libro", "Flag A", "Flag B", "Flag D",
                  "Scorrimento"].freeze

  def build_righe(workbook)
    workbook.add_worksheet(name: SHEET_RIGHE) do |sheet|
      sheet.add_row RIGHE_HEADER, style: @header_style
      righe_grezze_scope.find_each do |riga|
        sheet.add_row [
          riga.classe,
          riga.materia.codice,
          riga.materia.nome,
          riga.isbn,
          riga.titolo,
          riga.autore,
          riga.editore_codice,
          riga.editore,
          riga.sezioni,
          riga.alunni,
          riga.anno,
          riga.tipo_libro,
          riga.flag_a,
          riga.flag_b,
          riga.flag_d,
          riga.scorrimento ? "sì" : "no"
        ]
      end
    end
  end

  def righe_grezze_scope
    scope = RigaCapo.includes(:materia)
    scope = scope.where(classe: @classe)   if @classe
    scope = scope.where(materia: @materia) if @materia
    scope.joins(:materia).order("materie.ordine ASC, righe_capo.classe ASC, righe_capo.isbn ASC")
  end
```

- [ ] **Step 4: Eseguire il test (deve passare)**

```bash
bin/rails test test/services/classifiche_xlsx_test.rb
```

Atteso: 4 test, tutti verdi.

- [ ] **Step 5: Commit**

```bash
git add app/services/classifiche_xlsx.rb test/services/classifiche_xlsx_test.rb
git commit -m "feat(xlsx): build Righe grezze sheet"
```

---

### Task 6: Modalità filtrata per (classe, materia)

**Files:**
- Modify: `test/services/classifiche_xlsx_test.rb`

Niente modifiche al service: il filtro è già implementato (`coppie` e `righe_grezze_scope` gestiscono `@classe`/`@materia`). Questo task verifica che funzioni davvero.

- [ ] **Step 1: Aggiungere il test**

```ruby
  test "modalità filtrata limita tutti e tre i fogli a una coppia (classe, materia)" do
    sample = RigaCapo.where("sezioni > 0").first
    classe  = sample.classe
    materia = sample.materia

    package = ClassificheXlsx.new(classe: classe, materia: materia).call

    titoli  = package.workbook.worksheets.find { |s| s.name == "Classifiche titoli" }
    editori = package.workbook.worksheets.find { |s| s.name == "Classifiche editori" }
    righe   = package.workbook.worksheets.find { |s| s.name == "Righe grezze" }

    titoli.rows.drop(1).each do |row|
      assert_equal classe,          row.cells[0].value
      assert_equal materia.codice,  row.cells[1].value
    end

    editori.rows.drop(1).each do |row|
      assert_equal classe,          row.cells[0].value
      assert_equal materia.codice,  row.cells[1].value
    end

    expected = RigaCapo.where(classe: classe, materia: materia).count
    assert_equal expected, righe.rows.drop(1).size
  end
```

- [ ] **Step 2: Eseguire il test (deve passare al primo colpo)**

```bash
bin/rails test test/services/classifiche_xlsx_test.rb -n test_modalit_filtrata_limita_tutti_e_tre_i_fogli_a_una_coppia_classe_materia
```

Atteso: passa. Se fallisce, il bug è nel passaggio di `@classe`/`@materia` dalle Task 3/4/5 — controllare `coppie` e `righe_grezze_scope`.

- [ ] **Step 3: Commit**

```bash
git add test/services/classifiche_xlsx_test.rb
git commit -m "test(xlsx): verify filtered mode limits all three sheets"
```

---

### Task 7: Metodo `filename` e freeze pane

**Files:**
- Modify: `app/services/classifiche_xlsx.rb`
- Modify: `test/services/classifiche_xlsx_test.rb`

- [ ] **Step 1: Aggiungere i test fallenti**

```ruby
  test "filename completo deriva dal basename del caricamento" do
    Caricamento.last.update!(filename: "capo 2025.txt", caricato_il: Time.utc(2026, 5, 27))
    Time.stub :current, Time.utc(2026, 5, 27) do
      assert_equal "classifiche_capo_2025_20260527.xlsx", ClassificheXlsx.new.filename
    end
  end

  test "filename filtrato include classe e codice materia" do
    sample = RigaCapo.where("sezioni > 0").first
    Time.stub :current, Time.utc(2026, 5, 27) do
      service = ClassificheXlsx.new(classe: sample.classe, materia: sample.materia)
      assert_equal "classifica_C#{sample.classe}_#{sample.materia.codice}_20260527.xlsx",
                   service.filename
    end
  end

  test "freeze pane attivo sulla prima riga di ogni foglio" do
    package = ClassificheXlsx.new.call
    package.workbook.worksheets.each do |sheet|
      pane = sheet.sheet_view.pane
      assert_equal :frozen, pane.state, "pane non frozen su #{sheet.name}"
      assert_equal 1, pane.y_split, "y_split non 1 su #{sheet.name}"
    end
  end
```

- [ ] **Step 2: Eseguire i test (devono fallire)**

```bash
bin/rails test test/services/classifiche_xlsx_test.rb
```

Atteso: 3 nuovi test falliscono (`NoMethodError: undefined method 'filename'`, pane.state nil).

- [ ] **Step 3: Implementare `filename` e il freeze pane**

Aggiungere a `ClassificheXlsx`:

```ruby
  def filename
    date = Time.current.strftime("%Y%m%d")
    if @classe && @materia
      "classifica_C#{@classe}_#{@materia.codice}_#{date}.xlsx"
    else
      base = File.basename(ultimo_caricamento.filename.to_s, ".*")
      slug = base.gsub(/[^a-zA-Z0-9_-]+/, "_").squeeze("_").gsub(/\A_|_\z/, "")
      "classifiche_#{slug}_#{date}.xlsx"
    end
  end

  private

  def ultimo_caricamento
    @ultimo_caricamento ||= Caricamento.order(:caricato_il).last
  end
```

(spostare la `private` se non c'è già). Poi nei tre `build_*` aggiungere, subito dopo `sheet.add_row HEADER, …`:

```ruby
        sheet.sheet_view.pane do |pane|
          pane.state = :frozen
          pane.y_split = 1
          pane.top_left_cell = "A2"
          pane.active_pane = :bottom_left
        end
```

- [ ] **Step 4: Eseguire i test (devono passare)**

```bash
bin/rails test test/services/classifiche_xlsx_test.rb
```

Atteso: tutti i test verdi (7 al momento).

- [ ] **Step 5: Commit**

```bash
git add app/services/classifiche_xlsx.rb test/services/classifiche_xlsx_test.rb
git commit -m "feat(xlsx): filename helper and frozen header row"
```

---

### Task 8: Controller `EsportazioniController` + route

**Files:**
- Create: `app/controllers/esportazioni_controller.rb`
- Modify: `config/routes.rb`
- Create: `test/controllers/esportazioni_controller_test.rb`

- [ ] **Step 1: Scrivere i test fallenti**

Crea `test/controllers/esportazioni_controller_test.rb`:

```ruby
require "test_helper"

class EsportazioniControllerTest < ActionDispatch::IntegrationTest
  XLSX_MIME = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet".freeze

  setup do
    Materia.find_or_create_by!(codice: 200)  { |m| m.nome = "Linguaggi";  m.ordine = 10 }
    Materia.find_or_create_by!(codice: 300)  { |m| m.nome = "Discipline"; m.ordine = 20 }
    Materia.find_or_create_by!(codice: 1500) { |m| m.nome = "Alt";        m.ordine = 32 }
  end

  test "senza dati redirige a new_caricamento_path" do
    get "/esportazione.xlsx"
    assert_redirected_to new_caricamento_path
  end

  test "con dati scarica il workbook completo" do
    importa_fixture
    get "/esportazione.xlsx"
    assert_response :success
    assert_equal XLSX_MIME, response.media_type
    assert_match %r{attachment;.*filename="classifiche_.+\.xlsx"}, response["Content-Disposition"]
  end

  test "filtrato per classe e materia ha filename dedicato" do
    importa_fixture
    sample = RigaCapo.where("sezioni > 0").first
    get "/esportazione.xlsx", params: { classe: sample.classe, materia_id: sample.materia.id }
    assert_response :success
    assert_match %r{filename="classifica_C#{sample.classe}_#{sample.materia.codice}_\d{8}\.xlsx"},
                 response["Content-Disposition"]
  end

  test "materia_id inesistente restituisce 404" do
    importa_fixture
    get "/esportazione.xlsx", params: { classe: 1, materia_id: 999_999 }
    assert_response :not_found
  end

  private

  def importa_fixture
    file = Rack::Test::UploadedFile.new(
      Rails.root.join("test/fixtures/files/sample_capo_fixed.txt"),
      "text/plain"
    )
    CaricamentoCapo::Importer.new(file).call
  end
end
```

- [ ] **Step 2: Eseguire i test (devono fallire)**

```bash
bin/rails test test/controllers/esportazioni_controller_test.rb
```

Atteso: tutti falliscono per route mancante (404 / NoRoute).

- [ ] **Step 3: Aggiungere la route**

In `config/routes.rb`, prima di `root "classifiche#show"`, aggiungere:

```ruby
  resource :esportazione, only: :show, defaults: { format: :xlsx }
```

- [ ] **Step 4: Creare il controller**

Crea `app/controllers/esportazioni_controller.rb`:

```ruby
class EsportazioniController < ApplicationController
  def show
    return redirect_to(new_caricamento_path, notice: "Carica prima un file.") if RigaCapo.none?

    classe  = filtered_classe
    materia = (Materia.find(params[:materia_id]) if params[:materia_id].present?)
    classe  = nil if materia.nil?
    materia = nil if classe.nil?

    service = ClassificheXlsx.new(classe: classe, materia: materia)
    send_data service.call.to_stream.read,
              filename:    service.filename,
              type:        Mime[:xlsx],
              disposition: "attachment"
  end

  private

  def filtered_classe
    raw = params[:classe].to_s
    raw.match?(/\A[1-5]\z/) ? raw.to_i : nil
  end
end
```

- [ ] **Step 5: Eseguire i test (devono passare)**

```bash
bin/rails test test/controllers/esportazioni_controller_test.rb
```

Atteso: 4 test verdi.

- [ ] **Step 6: Commit**

```bash
git add app/controllers/esportazioni_controller.rb config/routes.rb test/controllers/esportazioni_controller_test.rb
git commit -m "feat(xlsx): EsportazioniController and resource route"
```

---

### Task 9: Link "Scarica XLSX" globale nella sidebar

**Files:**
- Modify: `app/views/classifiche/show.html.erb`

- [ ] **Step 1: Aggiungere il link nella sidebar desktop**

In `app/views/classifiche/show.html.erb`, sostituire il blocco "ultimo caricamento" della sidebar (righe ~50–57):

```erb
      <div class="mt-auto rounded-lg border border-stone-200 bg-white p-3 text-xs text-stone-500">
        <span class="block font-mono text-[11px] text-stone-700 break-all mb-1">
          <%= @ultimo_caricamento.filename %>
        </span>
        <span class="block mb-2">Caricato <%= l @ultimo_caricamento.caricato_il, format: :short %></span>
        <%= link_to "Sostituisci file →", new_caricamento_path,
              class: "text-orange-700 border-b border-orange-700/60 hover:border-orange-700" %>
      </div>
```

con:

```erb
      <div class="mt-auto rounded-lg border border-stone-200 bg-white p-3 text-xs text-stone-500">
        <span class="block font-mono text-[11px] text-stone-700 break-all mb-1">
          <%= @ultimo_caricamento.filename %>
        </span>
        <span class="block mb-2">Caricato <%= l @ultimo_caricamento.caricato_il, format: :short %></span>
        <div class="flex flex-col gap-1">
          <%= link_to "Scarica XLSX ↓", esportazione_path,
                class: "text-orange-700 border-b border-orange-700/60 hover:border-orange-700" %>
          <%= link_to "Sostituisci file →", new_caricamento_path,
                class: "text-orange-700 border-b border-orange-700/60 hover:border-orange-700" %>
        </div>
      </div>
```

- [ ] **Step 2: Aggiungere il link nel fallback mobile**

Sostituire (righe ~79–85):

```erb
      <div class="lg:hidden mb-4 flex flex-wrap items-baseline justify-between gap-2 text-xs text-stone-500">
        <span class="font-mono text-[11px] text-stone-700 break-all">
          <%= @ultimo_caricamento.filename %>
        </span>
        <%= link_to "Sostituisci file →", new_caricamento_path,
              class: "text-orange-700 border-b border-orange-700/60 hover:border-orange-700" %>
      </div>
```

con:

```erb
      <div class="lg:hidden mb-4 flex flex-wrap items-baseline justify-between gap-2 text-xs text-stone-500">
        <span class="font-mono text-[11px] text-stone-700 break-all">
          <%= @ultimo_caricamento.filename %>
        </span>
        <span class="flex gap-3">
          <%= link_to "Scarica XLSX ↓", esportazione_path,
                class: "text-orange-700 border-b border-orange-700/60 hover:border-orange-700" %>
          <%= link_to "Sostituisci file →", new_caricamento_path,
                class: "text-orange-700 border-b border-orange-700/60 hover:border-orange-700" %>
        </span>
      </div>
```

- [ ] **Step 3: Verificare che la suite passa**

```bash
bin/rails test
```

Atteso: tutti i test verdi.

- [ ] **Step 4: Commit**

```bash
git add app/views/classifiche/show.html.erb
git commit -m "feat(xlsx): global Scarica XLSX link in sidebar and mobile fallback"
```

---

### Task 10: Link "Esporta" per ogni (classe, materia)

**Files:**
- Modify: `app/views/classifiche/_classifica.html.erb`

- [ ] **Step 1: Aggiungere il link nella summary del partial**

In `app/views/classifiche/_classifica.html.erb`, dentro `<span class="flex items-center gap-1">` della `<summary>` (riga ~31), prima del bottone "demote", aggiungere:

```erb
      <%= link_to esportazione_path(classe: classe, materia_id: materia.id),
            title: "Esporta in Excel",
            class: "w-7 h-7 rounded-md text-stone-400 hover:bg-stone-100 hover:text-stone-700 inline-flex items-center justify-center",
            data: { turbo: false } do %>
        <svg width="13" height="13" viewBox="0 0 16 16" fill="none" stroke="currentColor"
             stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round">
          <path d="M8 2v9"/>
          <path d="M4 7l4 4 4-4"/>
          <path d="M3 14h10"/>
        </svg>
      <% end %>
```

Nota su `data-turbo: false`: senza questo, Turbo intercetta il click e tenta una navigazione AJAX di un payload binario; con `turbo: false` il browser fa download nativo.

- [ ] **Step 2: Verificare che la suite passa**

```bash
bin/rails test
```

Atteso: verde.

- [ ] **Step 3: Commit**

```bash
git add app/views/classifiche/_classifica.html.erb
git commit -m "feat(xlsx): per-classifica Esporta link in summary"
```

---

### Task 11: Smoke test manuale

**Files:** nessuno.

- [ ] **Step 1: Far partire l'app**

```bash
bin/dev
```

- [ ] **Step 2: Caricare un file di esempio**

In browser su `http://localhost:3000`, se la DB è vuota verrai redirizzato a `/caricamenti/new`. Carica `test/fixtures/files/sample_capo_fixed.txt`.

- [ ] **Step 3: Verificare il link globale**

Nella sidebar (o nel fallback mobile) clicca "Scarica XLSX ↓". Atteso: il browser scarica `classifiche_sample_capo_fixed_<data>.xlsx`. Aprilo: 3 fogli con header in grassetto, riga 1 freezata, righe presenti.

- [ ] **Step 4: Verificare il link per coppia**

Apri una classifica (per es. Classe 4 → una materia). Nella summary clicca l'icona freccia-giù. Atteso: scarica `classifica_C4_<codice>_<data>.xlsx` contenente solo le righe di quella coppia (più il foglio "Righe grezze" filtrato).

- [ ] **Step 5: Tornare allo stato pulito (opzionale)**

```bash
bin/rails db:reset
```

- [ ] **Step 6: Nessun commit** — è una verifica.

---

## Self-Review

**Spec coverage:**
- "Tre fogli (titoli, editori, righe grezze)" → Task 2 (skeleton), 3, 4, 5.
- "Modalità completa vs filtrata" → Task 3 (`coppie`), 5 (`righe_grezze_scope`), 6 (verifica).
- "Filename completo e filtrato" → Task 7.
- "Bold header, freeze prima riga, percent format" → header bold + percent in Task 3/4, freeze in Task 7. Autosize non implementato (vedi nota in fondo).
- "Controller + route" → Task 8.
- "Errori: DB vuoto, param parziali, materia_id inesistente, classe fuori range" → Task 8 (controller logic + 4 test).
- "Bottone globale sidebar + mobile" → Task 9.
- "Bottone per coppia in summary" → Task 10.
- "Test service" → Task 2–7. "Test controller" → Task 8.

**Placeholder scan:** nessun TBD/TODO; tutti gli step contengono codice eseguibile.

**Type consistency:** `ClassificheXlsx.new(classe:, materia:)` usato coerentemente in service, controller e test. Header arrays referenziati come costanti `TITOLI_HEADER` / `EDITORI_HEADER` / `RIGHE_HEADER` per leggibilità.

**Nota su autosize:** lo spec menzionava "colonne autosize". `caxlsx` non ha vero autosize; richiederebbe iterare sulle celle e calcolare la larghezza massima carattere-per-carattere. Esce dal nucleo della feature — può essere aggiunto in un task successivo con `sheet.column_widths nil, nil, ...` (auto-fit basato su contenuto stringa) se l'utente nota colonne strette. Per ora si lascia il default.

---

## Esecuzione

Plan complete and saved to `docs/plans/2026-05-27-export-xlsx-plan.md`. Due opzioni di esecuzione:

1. **Subagent-Driven (recommended)** — un subagent fresco per task, review tra un task e l'altro, iterazione rapida.
2. **Inline Execution** — esecuzione in questa sessione con checkpoint di review tra batch di task.

Quale preferisci?
