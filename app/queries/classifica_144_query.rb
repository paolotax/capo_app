class Classifica144Query
  # Famiglie editoriali pesate per editore. Coppie [classe, codice_materia] => coefficiente.
  # I tre sotto-filtri sono disgiunti, la loro unione è :classifica_144.
  FILTRI = {
    classifica_144: {
      titolo: "144",
      coefficienti: {
        [ 1, 1300 ] => 1.0,
        [ 4,  200 ] => 1.0,
        [ 4,  300 ] => 1.0,
        [ 4, 1050 ] => 0.5,
        [ 4, 1150 ] => 0.5
      }
    },
    triennio: {
      titolo: "Triennio",
      coefficienti: { [ 1, 1300 ] => 1.0 }
    },
    letture: {
      titolo: "Letture",
      coefficienti: { [ 4, 200 ] => 1.0 }
    },
    sussidiari: {
      titolo: "Sussidiari",
      coefficienti: { [ 4, 300 ] => 1.0, [ 4, 1050 ] => 0.5, [ 4, 1150 ] => 0.5 }
    }
  }.freeze

  DEFAULT_FILTRO = :classifica_144

  def self.resolve_filtro(key)
    sym = key.to_s.presence&.to_sym
    FILTRI.key?(sym) ? sym : DEFAULT_FILTRO
  end

  def initialize(filtro: DEFAULT_FILTRO)
    @filtro       = filtro
    @coefficienti = FILTRI.fetch(filtro).fetch(:coefficienti)
  end

  def titolo
    FILTRI.fetch(@filtro).fetch(:titolo)
  end

  def righe
    rows = base.to_a
    tot  = rows.sum { |r| r.sezioni.to_f }
    return [] if tot.zero?

    rows.map do |r|
      r.attributes.merge("quota" => (r.sezioni.to_f / tot * 100).round(1))
    end
  end

  private

  def base
    RigaCapo
      .joins(:materia)
      .where(filter_clause, *filter_values)
      .where("righe_capo.sezioni > 0")
      .group(:editore)
      .select("editore,
               SUM(righe_capo.sezioni * #{coeff_case_sql}) AS sezioni,
               SUM(righe_capo.alunni  * #{coeff_case_sql}) AS alunni,
               COUNT(DISTINCT righe_capo.isbn)             AS titoli")
      .order(Arel.sql("SUM(righe_capo.sezioni * #{coeff_case_sql}) DESC"))
  end

  def filter_clause
    ([ "(righe_capo.classe = ? AND materie.codice = ?)" ] * @coefficienti.size).join(" OR ")
  end

  def filter_values
    @coefficienti.keys.flatten
  end

  def coeff_case_sql
    whens = @coefficienti.map do |(classe, codice), coeff|
      "WHEN righe_capo.classe = #{classe} AND materie.codice = #{codice} THEN #{coeff}"
    end
    "(CASE #{whens.join(' ')} ELSE 0 END)"
  end
end
