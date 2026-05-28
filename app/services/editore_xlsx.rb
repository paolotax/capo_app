class EditoreXlsx
  HEADER = [ "Filtro", "Posizione editore", "Posizione generale", "Titolo", "Autore",
            "ISBN", "Materia codice", "Materia", "Classe", "Sezioni", "Alunni" ].freeze

  def initialize(editore:)
    @editore = editore.to_s
    @query   = EditoreDettaglioQuery.new(editore: @editore)
  end

  def call
    package = Axlsx::Package.new
    workbook = package.workbook
    workbook.styles do |styles|
      header_style = styles.add_style(b: true, bg_color: "EEEEEE")

      EditoriController::SOTTO_FILTRI.each do |filtro|
        build_sheet(workbook, filtro, header_style)
      end
    end
    package
  end

  def filename
    date = Time.current.strftime("%Y%m%d")
    "editore_#{slug(@editore)}_#{caricamento_slug}_#{date}.xlsx"
  end

  private

  def build_sheet(workbook, filtro, header_style)
    posizioni = @query.posizioni_per(filtro)
    righe     = @query.righe_per(filtro).to_a
    titolo    = Classifica144Query::FILTRI.dig(filtro, :titolo)

    workbook.add_worksheet(name: titolo) do |sheet|
      sheet.add_row HEADER, style: header_style
      freeze_header(sheet)
      righe.each_with_index do |r, i|
        sheet.add_row [
          titolo,
          i + 1,
          posizioni[[ r.classe, r.materia.codice, r.isbn ]],
          r.titolo,
          r.autore,
          r.isbn,
          r.materia.codice,
          r.materia.nome,
          r.classe,
          r.sezioni.to_i,
          r.alunni.to_i
        ]
      end
    end
  end

  def freeze_header(sheet)
    sheet.sheet_view.pane do |pane|
      pane.state = :frozen
      pane.y_split = 1
      pane.top_left_cell = "A2"
      pane.active_pane = :bottom_left
    end
  end

  def slug(string)
    string.gsub(/[^a-zA-Z0-9_-]+/, "_").squeeze("_").gsub(/\A_|_\z/, "").presence || "editore"
  end

  def caricamento_slug
    car = Caricamento.order(:caricato_il).last
    return "snapshot" unless car

    base = File.basename(car.filename.to_s, ".*")
    slug(base)
  end
end
