require "test_helper"

class ClassificheXlsxTest < ActiveSupport::TestCase
  include ActiveSupport::Testing::TimeHelpers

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

  test "produce un workbook con quattro fogli nominati" do
    package = ClassificheXlsx.new.call
    names = package.workbook.worksheets.map(&:name)
    assert_includes names, "Classifiche titoli"
    assert_includes names, "Classifiche editori"
    assert_includes names, "Righe grezze"
    assert_includes names, "Classifica 144"
    assert_equal "Righe grezze", names.last, "Righe grezze deve restare ultimo"
  end

  test "modalità filtrata salta il foglio Classifica 144" do
    sample = RigaCapo.where("sezioni > 0").first
    package = ClassificheXlsx.new(classe: sample.classe, materia: sample.materia).call
    names = package.workbook.worksheets.map(&:name)
    assert_not_includes names, "Classifica 144"
  end

  test "ogni kind di classifica produce un workbook con un solo foglio dedicato" do
    Materia.find_or_create_by!(codice: 1300) { |m| m.nome = "Prima"; m.ordine = 6 }
    RigaCapo.create!(caricamento: Caricamento.last,
                     materia: Materia.find_by(codice: 1300),
                     classe: 1, isbn: "p1", titolo: "P", autore: "a", editore: "EdA",
                     sezioni: 50, alunni: 850, scorrimento: false, anno: "2025",
                     editore_codice: "EDA")

    expected = {
      triennio:       "Classifica Triennio",
      letture:        "Classifica Letture",
      sussidiari:     "Classifica Sussidiari",
      classifica_144: "Classifica 144"
    }

    expected.each do |kind, sheet_name|
      package = ClassificheXlsx.new(kind: kind).call
      names = package.workbook.worksheets.map(&:name)
      # i kind senza dati ritornano workbook vuoto: filtriamo
      next if names.empty?
      assert_equal [sheet_name], names, "kind #{kind}: nome foglio inatteso"
    end
  end

  test "filename per ogni kind di classifica" do
    Caricamento.last.update!(filename: "capo 2025.txt", caricato_il: Time.utc(2026, 5, 27))
    travel_to(Time.utc(2026, 5, 27)) do
      Classifica144Query::FILTRI.each_key do |kind|
        assert_equal "classifica_#{kind}_capo_2025_20260527.xlsx",
                     ClassificheXlsx.new(kind: kind).filename
      end
    end
  end

  test "foglio titoli ha header atteso e contenuto aggregato per coppia" do
    package = ClassificheXlsx.new.call
    sheet = package.workbook.worksheets.find { |s| s.name == "Classifiche titoli" }

    header = sheet.rows.first.cells.map(&:value)
    assert_equal ["Classe", "Materia codice", "Materia", "Posizione", "ISBN",
                  "Titolo", "Autore", "Editore", "Sezioni", "Alunni", "Quota"],
                 header

    body = sheet.rows.to_a.drop(1)
    assert body.any?, "foglio titoli non deve essere vuoto"
    posizioni_uno = body.select { |r| r.cells[3].value == 1 }
    assert posizioni_uno.any?, "deve esserci almeno una riga con Posizione 1"

    body.group_by { |r| [r.cells[0].value, r.cells[1].value] }.each do |_pair, righe|
      sezioni = righe.map { |r| r.cells[8].value.to_i }
      assert_equal sezioni.sort.reverse, sezioni, "ordine Sezioni DESC nel blocco"
    end
  end

  test "foglio editori ha header atteso e una riga per editore distinto" do
    package = ClassificheXlsx.new.call
    sheet = package.workbook.worksheets.find { |s| s.name == "Classifiche editori" }

    header = sheet.rows.first.cells.map(&:value)
    assert_equal ["Classe", "Materia codice", "Materia", "Posizione", "Editore",
                  "Sezioni", "Alunni", "Titoli", "Quota"],
                 header

    body = sheet.rows.to_a.drop(1)
    assert body.any?, "foglio editori non deve essere vuoto"

    body.group_by { |r| [r.cells[0].value, r.cells[1].value] }.each do |_pair, righe|
      sezioni = righe.map { |r| r.cells[5].value.to_i }
      assert_equal sezioni.sort.reverse, sezioni
    end
  end

  test "foglio righe grezze contiene tutte le RigaCapo del caricamento" do
    package = ClassificheXlsx.new.call
    sheet = package.workbook.worksheets.find { |s| s.name == "Righe grezze" }

    header = sheet.rows.first.cells.map(&:value)
    assert_equal ["Classe", "Materia codice", "Materia", "ISBN", "Titolo", "Autore",
                  "Editore codice", "Editore", "Sezioni", "Alunni", "Anno",
                  "Tipo libro", "Flag A", "Flag B", "Flag D", "Scorrimento"],
                 header

    body = sheet.rows.to_a.drop(1)
    assert_equal RigaCapo.count, body.size

    valori_scorrimento = body.map { |r| r.cells[15].value }.uniq
    assert (valori_scorrimento - %w[sì no]).empty?,
           "Scorrimento deve essere 'sì' o 'no', visti: #{valori_scorrimento.inspect}"
  end

  test "modalità filtrata limita tutti e tre i fogli a una coppia (classe, materia)" do
    sample = RigaCapo.where("sezioni > 0").first
    classe  = sample.classe
    materia = sample.materia

    package = ClassificheXlsx.new(classe: classe, materia: materia).call

    titoli  = package.workbook.worksheets.find { |s| s.name == "Classifiche titoli" }
    editori = package.workbook.worksheets.find { |s| s.name == "Classifiche editori" }
    righe   = package.workbook.worksheets.find { |s| s.name == "Righe grezze" }

    titoli.rows.to_a.drop(1).each do |row|
      assert_equal classe,         row.cells[0].value
      assert_equal materia.codice, row.cells[1].value
    end

    editori.rows.to_a.drop(1).each do |row|
      assert_equal classe,         row.cells[0].value
      assert_equal materia.codice, row.cells[1].value
    end

    expected = RigaCapo.where(classe: classe, materia: materia).count
    assert_equal expected, righe.rows.to_a.drop(1).size
  end

  test "filename completo deriva dal basename del caricamento" do
    Caricamento.last.update!(filename: "capo 2025.txt", caricato_il: Time.utc(2026, 5, 27))
    travel_to(Time.utc(2026, 5, 27)) do
      assert_equal "classifiche_capo_2025_20260527.xlsx", ClassificheXlsx.new.filename
    end
  end

  test "filename filtrato include classe e codice materia" do
    sample = RigaCapo.where("sezioni > 0").first
    travel_to(Time.utc(2026, 5, 27)) do
      service = ClassificheXlsx.new(classe: sample.classe, materia: sample.materia)
      assert_equal "classifica_C#{sample.classe}_#{sample.materia.codice}_20260527.xlsx",
                   service.filename
    end
  end

  test "freeze pane attivo sulla prima riga di ogni foglio" do
    package = ClassificheXlsx.new.call
    package.workbook.worksheets.each do |sheet|
      pane = sheet.sheet_view.pane
      assert_equal "frozen", pane.state.to_s, "pane non frozen su #{sheet.name}"
      assert_equal 1, pane.y_split, "y_split non 1 su #{sheet.name}"
    end
  end
end
