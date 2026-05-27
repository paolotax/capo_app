class ClassificheXlsx
  SHEET_TITOLI  = "Classifiche titoli".freeze
  SHEET_EDITORI = "Classifiche editori".freeze
  SHEET_RIGHE   = "Righe grezze".freeze

  TITOLI_HEADER = ["Classe", "Materia codice", "Materia", "Posizione", "ISBN",
                   "Titolo", "Autore", "Editore", "Sezioni", "Alunni", "Quota"].freeze

  EDITORI_HEADER = ["Classe", "Materia codice", "Materia", "Posizione", "Editore",
                    "Sezioni", "Alunni", "Titoli", "Quota"].freeze

  def initialize(classe: nil, materia: nil)
    @classe  = classe
    @materia = materia
  end

  def call
    package = Axlsx::Package.new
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

  def build_righe(workbook)
    workbook.add_worksheet(name: SHEET_RIGHE) { |_sheet| }
  end
end
