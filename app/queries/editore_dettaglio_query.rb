class EditoreDettaglioQuery
  def initialize(editore:)
    @editore = editore
  end

  def posizione_144
    posizione_in(:classifica_144)
  end

  # Posizione di questo editore nella classifica-famiglia (es. :triennio).
  def posizione_in(filtro)
    classifica = (@classifiche_cache ||= {})[filtro] ||= Classifica144Query.new(filtro: filtro).righe
    idx = classifica.index { |r| r["editore"] == @editore }
    idx ? idx + 1 : nil
  end

  def righe_per(filtro)
    coppie = coefficienti(filtro).keys
    return RigaCapo.none if coppie.empty?

    where_clause = ([ "(righe_capo.classe = ? AND materie.codice = ?)" ] * coppie.size).join(" OR ")

    RigaCapo
      .includes(:materia)
      .joins(:materia)
      .where(editore: @editore)
      .where("righe_capo.sezioni > 0")
      .where(where_clause, *coppie.flatten)
      .order(sezioni: :desc, classe: :asc)
  end

  def subtotale_pesato(filtro)
    coppie = coefficienti(filtro)
    righe_per(filtro).sum do |r|
      coeff = coppie[[ r.classe, r.materia.codice ]] || 0
      r.sezioni.to_i * coeff
    end
  end

  # { [classe, codice_materia, isbn] => posizione_nella_classifica_generale }
  # Costruito una volta sola per filtro: per ogni coppia (classe, codice) del filtro
  # carica la ClassificaQuery (= ranking nazionale dei titoli in quella materia) e
  # indicizza l'ISBN sulla sua posizione.
  def posizioni_per(filtro)
    coefficienti(filtro).keys.each_with_object({}) do |(classe, codice), index|
      materia = Materia.find_by(codice: codice)
      next unless materia

      ClassificaQuery.new(classe: classe, materia: materia).righe.each_with_index do |row, i|
        index[[ classe, codice, row["isbn"] ]] = i + 1
      end
    end
  end

  private

  def coefficienti(filtro)
    Classifica144Query::FILTRI.fetch(filtro).fetch(:coefficienti)
  end
end
