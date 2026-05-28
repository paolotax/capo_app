require "test_helper"

class Classifica144QueryTest < ActiveSupport::TestCase
  setup do
    @car = Caricamento.create!(filename: "x", caricato_il: Time.current)

    @prima      = Materia.create!(codice: 1300, nome: "Libro della Prima",      ordine:  6)
    @linguaggi  = Materia.create!(codice:  200, nome: "Sussidiario Linguaggi",  ordine: 10)
    @discipline = Materia.create!(codice:  300, nome: "Sussidiario Discipline", ordine: 20)
    @antrop     = Materia.create!(codice: 1050, nome: "Discipline (Antrop)",    ordine: 21)
    @scient     = Materia.create!(codice: 1150, nome: "Discipline (Scient)",    ordine: 22)
    @rumore     = Materia.create!(codice:  400, nome: "Religione",              ordine: 30)
  end

  def riga(materia:, classe:, editore:, sezioni:, alunni: sezioni * 17, isbn: SecureRandom.hex(4))
    RigaCapo.create!(caricamento: @car, materia: materia, classe: classe,
                     isbn: isbn, titolo: "T-#{isbn}", autore: "A", editore: editore,
                     editore_codice: editore[0, 3].upcase, sezioni: sezioni, alunni: alunni,
                     scorrimento: false, anno: "2025")
  end

  test "esclude righe con (classe, materia) non valide per la 144" do
    riga(materia: @prima,      classe: 2, editore: "EdA", sezioni: 100) # prima ma classe sbagliata
    riga(materia: @linguaggi,  classe: 3, editore: "EdA", sezioni: 100) # linguaggi ma classe sbagliata
    riga(materia: @rumore,     classe: 4, editore: "EdA", sezioni: 100) # materia fuori 144
    riga(materia: @prima,      classe: 1, editore: "EdA", sezioni:  10) # valida

    rows = Classifica144Query.new.righe
    assert_equal 1, rows.size
    assert_equal "EdA", rows.first["editore"]
    assert_equal 10.0, rows.first["sezioni"]
  end

  test "esclude sezioni == 0" do
    riga(materia: @prima, classe: 1, editore: "EdA", sezioni: 0)
    assert_empty Classifica144Query.new.righe
  end

  test "applica coefficiente 0.5 ai mezzi sussidiari (antrop, scient)" do
    riga(materia: @antrop, classe: 4, editore: "EdA", sezioni: 100, alunni: 1700)
    riga(materia: @scient, classe: 4, editore: "EdA", sezioni:  40, alunni:  680)

    rows = Classifica144Query.new.righe
    assert_equal 1, rows.size
    assert_in_delta 70.0,   rows.first["sezioni"], 0.001 # (100 + 40) * 0.5
    assert_in_delta 1190.0, rows.first["alunni"],  0.001 # (1700 + 680) * 0.5
  end

  test "i due modelli di adozione pesano uguale (monovolume vs antrop+scient)" do
    # Editore M: linguaggi + monovolume → 100 + 100 = 200
    riga(materia: @linguaggi,  classe: 4, editore: "EdM", sezioni: 100)
    riga(materia: @discipline, classe: 4, editore: "EdM", sezioni: 100)

    # Editore S: linguaggi + antrop + scient → 100 + 100*0.5 + 100*0.5 = 200
    riga(materia: @linguaggi,  classe: 4, editore: "EdS", sezioni: 100)
    riga(materia: @antrop,     classe: 4, editore: "EdS", sezioni: 100)
    riga(materia: @scient,     classe: 4, editore: "EdS", sezioni: 100)

    rows = Classifica144Query.new.righe
    edm  = rows.find { |r| r["editore"] == "EdM" }
    eds  = rows.find { |r| r["editore"] == "EdS" }
    assert_in_delta 200.0, edm["sezioni"], 0.001
    assert_in_delta 200.0, eds["sezioni"], 0.001
    assert_in_delta 50.0,  edm["quota"],   0.05
    assert_in_delta 50.0,  eds["quota"],   0.05
  end

  test "ordina per sezioni pesate decrescente e conta i titoli (ISBN distinti)" do
    riga(materia: @prima,     classe: 1, editore: "EdA", sezioni: 200, isbn: "p-A1")
    riga(materia: @linguaggi, classe: 4, editore: "EdA", sezioni:  50, isbn: "l-A1")
    riga(materia: @prima,     classe: 1, editore: "EdB", sezioni: 100, isbn: "p-B1")

    rows = Classifica144Query.new.righe
    assert_equal %w[EdA EdB], rows.map { |r| r["editore"] }
    eda = rows.first
    assert_in_delta 250.0, eda["sezioni"], 0.001
    assert_equal 2, eda["titoli"]
  end

  test "quota somma a 100" do
    riga(materia: @prima, classe: 1, editore: "EdA", sezioni: 70)
    riga(materia: @prima, classe: 1, editore: "EdB", sezioni: 30)
    quote = Classifica144Query.new.righe.map { |r| r["quota"] }
    assert_in_delta 100.0, quote.sum, 0.1
  end

  test "ritorna [] quando non ci sono righe valide" do
    riga(materia: @rumore, classe: 4, editore: "EdA", sezioni: 100)
    assert_empty Classifica144Query.new.righe
  end

  test "filtro :triennio conta solo (1, 1300)" do
    riga(materia: @prima,     classe: 1, editore: "EdA", sezioni: 100)
    riga(materia: @linguaggi, classe: 4, editore: "EdA", sezioni: 999) # fuori dal filtro
    rows = Classifica144Query.new(filtro: :triennio).righe
    assert_equal 1, rows.size
    assert_in_delta 100.0, rows.first["sezioni"], 0.001
  end

  test "filtro :letture conta solo (4, 200)" do
    riga(materia: @linguaggi, classe: 4, editore: "EdA", sezioni: 80)
    riga(materia: @prima,     classe: 1, editore: "EdA", sezioni: 999) # fuori dal filtro
    rows = Classifica144Query.new(filtro: :letture).righe
    assert_equal 1, rows.size
    assert_in_delta 80.0, rows.first["sezioni"], 0.001
  end

  test "filtro :sussidiari somma monovolume + mezzi (antrop/scient × 0.5)" do
    riga(materia: @discipline, classe: 4, editore: "EdA", sezioni: 100) # 100×1.0
    riga(materia: @antrop,     classe: 4, editore: "EdA", sezioni:  50) #  50×0.5
    riga(materia: @scient,     classe: 4, editore: "EdA", sezioni:  30) #  30×0.5
    rows = Classifica144Query.new(filtro: :sussidiari).righe
    assert_in_delta 140.0, rows.first["sezioni"], 0.001
  end

  test "144 == triennio + letture + sussidiari (per ogni editore)" do
    riga(materia: @prima,      classe: 1, editore: "EdA", sezioni: 70)
    riga(materia: @linguaggi,  classe: 4, editore: "EdA", sezioni: 60)
    riga(materia: @discipline, classe: 4, editore: "EdA", sezioni: 50)
    riga(materia: @antrop,     classe: 4, editore: "EdA", sezioni: 20)
    riga(materia: @scient,     classe: 4, editore: "EdA", sezioni: 10)

    somma_parti = %i[triennio letture sussidiari].sum do |f|
      Classifica144Query.new(filtro: f).righe.sum { |r| r["sezioni"].to_f }
    end
    totale_144 = Classifica144Query.new(filtro: :classifica_144).righe.sum { |r| r["sezioni"].to_f }
    assert_in_delta totale_144, somma_parti, 0.001
  end

  test "resolve_filtro accetta solo chiavi note, fallback al default" do
    assert_equal :classifica_144, Classifica144Query.resolve_filtro(nil)
    assert_equal :classifica_144, Classifica144Query.resolve_filtro("")
    assert_equal :classifica_144, Classifica144Query.resolve_filtro("bogus")
    assert_equal :letture,        Classifica144Query.resolve_filtro("letture")
    assert_equal :sussidiari,     Classifica144Query.resolve_filtro(:sussidiari)
  end
end
