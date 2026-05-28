require "test_helper"

class EditoreDettaglioQueryTest < ActiveSupport::TestCase
  setup do
    @car = Caricamento.create!(filename: "x", caricato_il: Time.current)

    @prima      = Materia.create!(codice: 1300, nome: "Libro della Prima",      ordine:  6)
    @linguaggi  = Materia.create!(codice:  200, nome: "Sussidiario Linguaggi",  ordine: 10)
    @discipline = Materia.create!(codice:  300, nome: "Sussidiario Discipline", ordine: 20)
    @antrop     = Materia.create!(codice: 1050, nome: "Discipline (Antrop)",    ordine: 21)
    @scient     = Materia.create!(codice: 1150, nome: "Discipline (Scient)",    ordine: 22)
  end

  def riga(materia:, classe:, editore:, sezioni:, alunni: sezioni * 17, isbn: SecureRandom.hex(4))
    RigaCapo.create!(caricamento: @car, materia: materia, classe: classe,
                     isbn: isbn, titolo: "T-#{isbn}", autore: "A", editore: editore,
                     editore_codice: editore[0, 3].upcase, sezioni: sezioni, alunni: alunni,
                     scorrimento: false, anno: "2025")
  end

  test "posizione_144 ritorna 1 per il leader, nil se editore assente" do
    riga(materia: @prima, classe: 1, editore: "EdLeader",  sezioni: 200)
    riga(materia: @prima, classe: 1, editore: "EdSecondo", sezioni: 100)

    assert_equal 1, EditoreDettaglioQuery.new(editore: "EdLeader").posizione_144
    assert_equal 2, EditoreDettaglioQuery.new(editore: "EdSecondo").posizione_144
    assert_nil EditoreDettaglioQuery.new(editore: "EdAssente").posizione_144
  end

  test "righe_per :triennio restituisce solo le righe (1, 1300) dell'editore" do
    riga(materia: @prima,     classe: 1, editore: "EdA", sezioni: 100, isbn: "p1")
    riga(materia: @linguaggi, classe: 4, editore: "EdA", sezioni:  80, isbn: "l1")
    riga(materia: @prima,     classe: 1, editore: "EdB", sezioni:  50, isbn: "p2") # altro editore

    rows = EditoreDettaglioQuery.new(editore: "EdA").righe_per(:triennio)
    assert_equal 1, rows.size
    assert_equal "p1", rows.first.isbn
  end

  test "righe_per :sussidiari include monovolume + antrop + scient" do
    riga(materia: @discipline, classe: 4, editore: "EdA", sezioni: 100, isbn: "d1")
    riga(materia: @antrop,     classe: 4, editore: "EdA", sezioni:  50, isbn: "a1")
    riga(materia: @scient,     classe: 4, editore: "EdA", sezioni:  30, isbn: "s1")
    riga(materia: @linguaggi,  classe: 4, editore: "EdA", sezioni: 999, isbn: "l1") # fuori filtro

    rows = EditoreDettaglioQuery.new(editore: "EdA").righe_per(:sussidiari)
    assert_equal %w[d1 a1 s1].sort, rows.map(&:isbn).sort
  end

  test "righe_per esclude sezioni == 0 e ordina per sezioni DESC" do
    riga(materia: @prima, classe: 1, editore: "EdA", sezioni: 0,   isbn: "z")
    riga(materia: @prima, classe: 1, editore: "EdA", sezioni: 200, isbn: "p1")
    riga(materia: @prima, classe: 1, editore: "EdA", sezioni: 50,  isbn: "p2")

    rows = EditoreDettaglioQuery.new(editore: "EdA").righe_per(:triennio)
    assert_equal %w[p1 p2], rows.map(&:isbn)
  end

  test "subtotale_pesato applica i coefficienti delle FILTRI" do
    riga(materia: @discipline, classe: 4, editore: "EdA", sezioni: 100) # 100×1.0
    riga(materia: @antrop,     classe: 4, editore: "EdA", sezioni:  50) #  50×0.5
    riga(materia: @scient,     classe: 4, editore: "EdA", sezioni:  30) #  30×0.5

    assert_in_delta 140.0,
                    EditoreDettaglioQuery.new(editore: "EdA").subtotale_pesato(:sussidiari),
                    0.001
  end

  test "subtotale_pesato per filtro vuoto ritorna 0" do
    riga(materia: @linguaggi, classe: 4, editore: "EdA", sezioni: 100) # fuori da :triennio
    assert_equal 0.0, EditoreDettaglioQuery.new(editore: "EdA").subtotale_pesato(:triennio)
  end

  test "posizioni_per ritorna la posizione di ogni isbn nella ClassificaQuery della sua coppia" do
    # leader nazionale di Prima: EdLeader con 300
    riga(materia: @prima, classe: 1, editore: "EdLeader", sezioni: 300, isbn: "p1")
    riga(materia: @prima, classe: 1, editore: "EdA",      sezioni: 100, isbn: "p2")
    riga(materia: @prima, classe: 1, editore: "EdA",      sezioni:  50, isbn: "p3")

    idx = EditoreDettaglioQuery.new(editore: "EdA").posizioni_per(:triennio)
    assert_equal 1, idx[[ 1, 1300, "p1" ]]
    assert_equal 2, idx[[ 1, 1300, "p2" ]]
    assert_equal 3, idx[[ 1, 1300, "p3" ]]
  end

  test "quota_in ritorna la percentuale di mercato dell'editore nella classifica-famiglia" do
    riga(materia: @prima, classe: 1, editore: "EdA", sezioni: 70)
    riga(materia: @prima, classe: 1, editore: "EdB", sezioni: 30)

    q = EditoreDettaglioQuery.new(editore: "EdA")
    assert_in_delta 70.0, q.quota_in(:triennio), 0.05
    assert_nil EditoreDettaglioQuery.new(editore: "EdAssente").quota_in(:triennio)
  end

  test "posizione_in ritorna il rank dell'editore in ciascuna classifica-famiglia" do
    # Triennio: EdLeader davanti, EdA secondo
    riga(materia: @prima, classe: 1, editore: "EdLeader", sezioni: 200)
    riga(materia: @prima, classe: 1, editore: "EdA",      sezioni: 100)
    # Letture: EdA davanti, EdLeader secondo
    riga(materia: @linguaggi, classe: 4, editore: "EdA",      sezioni: 90)
    riga(materia: @linguaggi, classe: 4, editore: "EdLeader", sezioni: 40)

    q = EditoreDettaglioQuery.new(editore: "EdA")
    assert_equal 2, q.posizione_in(:triennio)
    assert_equal 1, q.posizione_in(:letture)
    assert_nil      q.posizione_in(:sussidiari) # nessun titolo di EdA in :sussidiari
  end

  test "posizioni_per copre tutte le coppie di un filtro multi-materia" do
    riga(materia: @discipline, classe: 4, editore: "EdA", sezioni: 100, isbn: "d1")
    riga(materia: @antrop,     classe: 4, editore: "EdA", sezioni:  50, isbn: "a1")
    riga(materia: @scient,     classe: 4, editore: "EdA", sezioni:  30, isbn: "s1")

    idx = EditoreDettaglioQuery.new(editore: "EdA").posizioni_per(:sussidiari)
    assert_equal 1, idx[[ 4,  300, "d1" ]]
    assert_equal 1, idx[[ 4, 1050, "a1" ]]
    assert_equal 1, idx[[ 4, 1150, "s1" ]]
  end
end
