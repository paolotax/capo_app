class Classifica144Controller < ApplicationController
  def show
    return redirect_to(new_caricamento_path) if RigaCapo.none?

    @ultimo_caricamento = Caricamento.order(:caricato_il).last
    @filtri             = Classifica144Query::FILTRI
    @filtro             = Classifica144Query.resolve_filtro(params[:filtro])
    query               = Classifica144Query.new(filtro: @filtro)
    @titolo             = query.titolo
    @righe              = query.righe
  end
end
