require "test_helper"

class Classifica144ControllerTest < ActionDispatch::IntegrationTest
  test "GET show with empty DB redirects to upload" do
    RigaCapo.delete_all
    Caricamento.delete_all
    get classifica_144_path
    assert_redirected_to new_caricamento_path
  end

  test "GET show renders top editori sorted by sezioni pesate" do
    prima     = Materia.find_or_create_by!(codice: 1300) { |m| m.nome = "Prima";     m.ordine =  6 }
    linguaggi = Materia.find_or_create_by!(codice:  200) { |m| m.nome = "Linguaggi"; m.ordine = 10 }
    car = Caricamento.create!(filename: "x", caricato_il: Time.current, righe_count: 2)

    RigaCapo.create!(caricamento: car, materia: prima, classe: 1,
                     isbn: "1", titolo: "P", autore: "a", editore: "EdAlfa",
                     sezioni: 200, alunni: 3400, scorrimento: false, anno: "2025",
                     editore_codice: "ALF")
    RigaCapo.create!(caricamento: car, materia: linguaggi, classe: 4,
                     isbn: "2", titolo: "L", autore: "a", editore: "EdBeta",
                     sezioni: 50, alunni: 850, scorrimento: false, anno: "2025",
                     editore_codice: "BET")

    get classifica_144_path
    assert_response :success
    assert_select "h1", /Classifica/
    assert_select "td", /EdAlfa/
    assert_select "td", /EdBeta/
  end

  test "GET show renders empty state when no valid rows for 144" do
    rumore = Materia.find_or_create_by!(codice: 400) { |m| m.nome = "Religione"; m.ordine = 30 }
    car = Caricamento.create!(filename: "x", caricato_il: Time.current, righe_count: 1)
    RigaCapo.create!(caricamento: car, materia: rumore, classe: 4,
                     isbn: "1", titolo: "R", autore: "a", editore: "EdR",
                     sezioni: 10, alunni: 170, scorrimento: false, anno: "2025",
                     editore_codice: "EDR")

    get classifica_144_path
    assert_response :success
    assert_select "div", /Nessuna adozione valida/
  end

  test "GET show con ?filtro=letture mostra solo l'aggregato letture" do
    prima     = Materia.find_or_create_by!(codice: 1300) { |m| m.nome = "Prima";     m.ordine =  6 }
    linguaggi = Materia.find_or_create_by!(codice:  200) { |m| m.nome = "Linguaggi"; m.ordine = 10 }
    car = Caricamento.create!(filename: "x", caricato_il: Time.current, righe_count: 2)
    RigaCapo.create!(caricamento: car, materia: prima, classe: 1,
                     isbn: "p1", titolo: "P", autore: "a", editore: "EdSoloPrima",
                     sezioni: 200, alunni: 3400, scorrimento: false, anno: "2025",
                     editore_codice: "PRI")
    RigaCapo.create!(caricamento: car, materia: linguaggi, classe: 4,
                     isbn: "l1", titolo: "L", autore: "a", editore: "EdSoloLetture",
                     sezioni: 50, alunni: 850, scorrimento: false, anno: "2025",
                     editore_codice: "LET")

    get classifica_144_path, params: { filtro: "letture" }
    assert_response :success
    assert_select "td", /EdSoloLetture/
    assert_select "td", text: /EdSoloPrima/, count: 0
  end

  test "GET show con ?filtro=bogus cade sul default 144" do
    prima = Materia.find_or_create_by!(codice: 1300) { |m| m.nome = "Prima"; m.ordine = 6 }
    car = Caricamento.create!(filename: "x", caricato_il: Time.current, righe_count: 1)
    RigaCapo.create!(caricamento: car, materia: prima, classe: 1,
                     isbn: "p1", titolo: "P", autore: "a", editore: "EdAny",
                     sezioni: 10, alunni: 170, scorrimento: false, anno: "2025",
                     editore_codice: "ANY")

    get classifica_144_path, params: { filtro: "bogus" }
    assert_response :success
    assert_select "h1", /144/
  end
end
