require "test_helper"

class EditoreXlsxTest < ActiveSupport::TestCase
  include ActiveSupport::Testing::TimeHelpers

  setup do
    @prima     = Materia.find_or_create_by!(codice: 1300) { |m| m.nome = "Prima";     m.ordine =  6 }
    @linguaggi = Materia.find_or_create_by!(codice:  200) { |m| m.nome = "Linguaggi"; m.ordine = 10 }
    @car = Caricamento.create!(filename: "capo 2025.txt", caricato_il: Time.utc(2026, 5, 27))
    RigaCapo.create!(caricamento: @car, materia: @prima, classe: 1,
                     isbn: "p1", titolo: "PRIMER ALFA", autore: "a", editore: "EdAlfa",
                     sezioni: 200, alunni: 3400, scorrimento: false, anno: "2025",
                     editore_codice: "ALF")
    RigaCapo.create!(caricamento: @car, materia: @linguaggi, classe: 4,
                     isbn: "l1", titolo: "LETTURE ALFA", autore: "a", editore: "EdAlfa",
                     sezioni: 50, alunni: 850, scorrimento: false, anno: "2025",
                     editore_codice: "ALF")
  end

  test "workbook contiene tre fogli, uno per ciascuna famiglia" do
    package = EditoreXlsx.new(editore: "EdAlfa").call
    names = package.workbook.worksheets.map(&:name)
    assert_equal [ "Triennio", "Letture", "Sussidiari" ], names
  end

  test "foglio Triennio elenca il PRIMER ALFA con posizione editore=1 e generale=1" do
    package = EditoreXlsx.new(editore: "EdAlfa").call
    sheet = package.workbook.worksheets.find { |s| s.name == "Triennio" }
    body  = sheet.rows.to_a.drop(1)
    assert_equal 1, body.size
    row = body.first.cells.map(&:value)
    assert_equal "Triennio",     row[0]
    assert_equal 1,              row[1] # posizione editore
    assert_equal 1,              row[2] # posizione generale (è l'unico nella classifica)
    assert_equal "PRIMER ALFA",  row[3]
    assert_equal "p1",           row[5]
    assert_equal 1300,           row[6]
    assert_equal 1,              row[8]
    assert_equal 200,            row[9]
  end

  test "filename include editore e basename del caricamento" do
    travel_to(Time.utc(2026, 5, 27)) do
      assert_equal "editore_EdAlfa_capo_2025_20260527.xlsx",
                   EditoreXlsx.new(editore: "EdAlfa").filename
    end
  end

  test "freeze pane attivo sui tre fogli" do
    package = EditoreXlsx.new(editore: "EdAlfa").call
    package.workbook.worksheets.each do |sheet|
      assert_equal "frozen", sheet.sheet_view.pane.state.to_s
    end
  end
end
