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
