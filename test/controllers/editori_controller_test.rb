require "test_helper"

class EditoriControllerTest < ActionDispatch::IntegrationTest
  setup do
    @prima     = Materia.find_or_create_by!(codice: 1300) { |m| m.nome = "Prima";     m.ordine =  6 }
    @linguaggi = Materia.find_or_create_by!(codice:  200) { |m| m.nome = "Linguaggi"; m.ordine = 10 }
    @car = Caricamento.create!(filename: "x", caricato_il: Time.current, righe_count: 2)
    RigaCapo.create!(caricamento: @car, materia: @prima, classe: 1,
                     isbn: "p1", titolo: "P", autore: "a", editore: "EdAlfa",
                     sezioni: 200, alunni: 3400, scorrimento: false, anno: "2025",
                     editore_codice: "ALF")
    RigaCapo.create!(caricamento: @car, materia: @linguaggi, classe: 4,
                     isbn: "l1", titolo: "L", autore: "a", editore: "EdAlfa",
                     sezioni: 50, alunni: 850, scorrimento: false, anno: "2025",
                     editore_codice: "ALF")
  end

  test "GET show senza nome redirige alla 144" do
    get editore_path
    assert_redirected_to classifica_144_path
  end

  test "GET show con DB vuoto redirige a /caricamenti/new" do
    RigaCapo.delete_all
    Caricamento.delete_all
    get editore_path(nome: "EdAlfa")
    assert_redirected_to new_caricamento_path
  end

  test "GET show mostra header e tre sezioni" do
    get editore_path(nome: "EdAlfa")
    assert_response :success
    assert_select "h1", /EdAlfa/
    assert_select "h2", /Triennio/
    assert_select "h2", /Letture/
    assert_select "h2", /Sussidiari/
    assert_select "span", text: "P"   # titolo del libro di prima
    assert_select "span", text: "L"   # titolo del sussidiario linguaggi
  end

  test "GET show per editore inesistente mostra le 3 sezioni vuote" do
    get editore_path(nome: "EdInventato")
    assert_response :success
    assert_select "h1", /EdInventato/
    assert_select "div", /Nessun titolo/
  end
end
