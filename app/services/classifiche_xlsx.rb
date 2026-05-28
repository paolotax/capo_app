class ClassificheXlsx
  SHEET_TITOLI  = "Classifiche titoli".freeze
  SHEET_EDITORI = "Classifiche editori".freeze
  SHEET_144     = "Classifica 144".freeze
  SHEET_RIGHE   = "Righe grezze".freeze

  CLASSIFICA_KINDS = Classifica144Query::FILTRI.keys.freeze

  TITOLI_HEADER = ["Classe", "Materia codice", "Materia", "Posizione", "ISBN",
                   "Titolo", "Autore", "Editore", "Sezioni", "Alunni", "Quota"].freeze

  EDITORI_HEADER = ["Classe", "Materia codice", "Materia", "Posizione", "Editore",
                    "Sezioni", "Alunni", "Titoli", "Quota"].freeze

  EDITORI_144_HEADER = ["Posizione", "Editore", "Sezioni pesate", "Alunni pesati",
                        "Titoli", "Quota"].freeze

  RIGHE_HEADER = ["Classe", "Materia codice", "Materia", "ISBN", "Titolo", "Autore",
                  "Editore codice", "Editore", "Sezioni", "Alunni", "Anno",
                  "Tipo libro", "Flag A", "Flag B", "Flag D", "Scorrimento"].freeze

  def initialize(classe: nil, materia: nil, kind: nil)
    @classe  = classe
    @materia = materia
    @kind    = kind
  end

  def call
    package = Axlsx::Package.new
    workbook = package.workbook
    workbook.styles do |styles|
      @header_style  = styles.add_style(b: true, bg_color: "EEEEEE")
      @percent_style = styles.add_style(format_code: "0.0%")

      if classifica_kind?
        build_classifica(workbook, @kind)
      else
        build_titoli(workbook)
        build_editori(workbook)
        build_classifica(workbook, :classifica_144) unless @classe || @materia
        build_righe(workbook)
      end
    end
    package
  end

  def filename
    date = Time.current.strftime("%Y%m%d")
    if classifica_kind?
      "classifica_#{@kind}_#{caricamento_slug}_#{date}.xlsx"
    elsif @classe && @materia
      "classifica_C#{@classe}_#{@materia.codice}_#{date}.xlsx"
    else
      "classifiche_#{caricamento_slug}_#{date}.xlsx"
    end
  end

  private

  def classifica_kind?
    CLASSIFICA_KINDS.include?(@kind)
  end

  def ultimo_caricamento
    @ultimo_caricamento ||= Caricamento.order(:caricato_il).last
  end

  def caricamento_slug
    base = File.basename(ultimo_caricamento.filename.to_s, ".*")
    base.gsub(/[^a-zA-Z0-9_-]+/, "_").squeeze("_").gsub(/\A_|_\z/, "")
  end

  def freeze_header(sheet)
    sheet.sheet_view.pane do |pane|
      pane.state = :frozen
      pane.y_split = 1
      pane.top_left_cell = "A2"
      pane.active_pane = :bottom_left
    end
  end

  def build_titoli(workbook)
    workbook.add_worksheet(name: SHEET_TITOLI) do |sheet|
      sheet.add_row TITOLI_HEADER, style: @header_style
      freeze_header(sheet)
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
      freeze_header(sheet)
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

  def build_classifica(workbook, kind)
    query = Classifica144Query.new(filtro: kind)
    righe = query.righe
    return if righe.empty?

    sheet_name = "Classifica #{query.titolo}"
    workbook.add_worksheet(name: sheet_name) do |sheet|
      sheet.add_row EDITORI_144_HEADER, style: @header_style
      freeze_header(sheet)
      righe.each_with_index do |r, i|
        sheet.add_row(
          [
            i + 1,
            r["editore"],
            r["sezioni"].to_f.round(2),
            r["alunni"].to_f.round(2),
            r["titoli"].to_i,
            r["quota"].to_f / 100.0
          ],
          style: [nil, nil, nil, nil, nil, @percent_style]
        )
      end
    end
  end

  def build_righe(workbook)
    workbook.add_worksheet(name: SHEET_RIGHE) do |sheet|
      sheet.add_row RIGHE_HEADER, style: @header_style
      freeze_header(sheet)
      righe_grezze_scope.find_each do |riga|
        sheet.add_row [
          riga.classe,
          riga.materia.codice,
          riga.materia.nome,
          riga.isbn,
          riga.titolo,
          riga.autore,
          riga.editore_codice,
          riga.editore,
          riga.sezioni,
          riga.alunni,
          riga.anno,
          riga.tipo_libro,
          riga.flag_a,
          riga.flag_b,
          riga.flag_d,
          riga.scorrimento ? "sì" : "no"
        ]
      end
    end
  end

  def righe_grezze_scope
    scope = RigaCapo.includes(:materia)
    scope = scope.where(classe: @classe)   if @classe
    scope = scope.where(materia: @materia) if @materia
    scope.joins(:materia).order("materie.ordine ASC, righe_capo.classe ASC, righe_capo.isbn ASC")
  end
end
