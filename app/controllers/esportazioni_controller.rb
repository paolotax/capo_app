class EsportazioniController < ApplicationController
  def show
    return redirect_to(new_caricamento_path, notice: "Carica prima un file.") if RigaCapo.none?

    classe  = filtered_classe
    materia = (Materia.find(params[:materia_id]) if params[:materia_id].present?)
    classe  = nil if materia.nil?
    materia = nil if classe.nil?

    service = ClassificheXlsx.new(classe: classe, materia: materia, kind: filtered_kind)
    send_data service.call.to_stream.read,
              filename:    service.filename,
              type:        Mime[:xlsx],
              disposition: "attachment"
  end

  private

  def filtered_classe
    raw = params[:classe].to_s
    raw.match?(/\A[1-5]\z/) ? raw.to_i : nil
  end

  def filtered_kind
    sym = params[:kind].to_s.presence&.to_sym
    sym if ClassificheXlsx::CLASSIFICA_KINDS.include?(sym)
  end
end
