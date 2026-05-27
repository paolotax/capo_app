class ClassificheXlsx
  SHEET_TITOLI  = "Classifiche titoli".freeze
  SHEET_EDITORI = "Classifiche editori".freeze
  SHEET_RIGHE   = "Righe grezze".freeze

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
    workbook.add_worksheet(name: SHEET_TITOLI) { |_sheet| }
  end

  def build_editori(workbook)
    workbook.add_worksheet(name: SHEET_EDITORI) { |_sheet| }
  end

  def build_righe(workbook)
    workbook.add_worksheet(name: SHEET_RIGHE) { |_sheet| }
  end
end
