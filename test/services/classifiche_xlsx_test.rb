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
