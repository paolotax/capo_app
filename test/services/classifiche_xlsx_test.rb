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
end
