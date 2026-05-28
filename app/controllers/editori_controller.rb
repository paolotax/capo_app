class EditoriController < ApplicationController
  SOTTO_FILTRI = %i[triennio letture sussidiari].freeze

  def show
    return redirect_to(new_caricamento_path) if RigaCapo.none?

    @editore = params[:nome].to_s
    return redirect_to(classifica_144_path) if @editore.blank?

    respond_to do |format|
      format.html { render_html }
      format.xlsx { render_xlsx }
    end
  end

  private

  def render_html
    @ultimo_caricamento = Caricamento.order(:caricato_il).last
    query               = EditoreDettaglioQuery.new(editore: @editore)

    @posizione_144 = query.posizione_144
    @quota_144     = query.quota_in(:classifica_144)
    @sezioni_144   = query.subtotale_pesato(:classifica_144)
    @sezioni_per_filtro    = SOTTO_FILTRI.index_with { |f| query.subtotale_pesato(f) }
    @posizioni_per_filtro  = SOTTO_FILTRI.index_with { |f| query.posizioni_per(f) }
    @righe_per_filtro      = SOTTO_FILTRI.index_with { |f| query.righe_per(f).to_a }
    @posizione_per_filtro  = SOTTO_FILTRI.index_with { |f| query.posizione_in(f) }
    @quota_per_filtro      = SOTTO_FILTRI.index_with { |f| query.quota_in(f) }
    @titoli_per_filtro     = SOTTO_FILTRI.index_with { |f| Classifica144Query::FILTRI.dig(f, :titolo) }
  end

  def render_xlsx
    service = EditoreXlsx.new(editore: @editore)
    send_data service.call.to_stream.read,
              filename:    service.filename,
              type:        Mime[:xlsx],
              disposition: "attachment"
  end
end
