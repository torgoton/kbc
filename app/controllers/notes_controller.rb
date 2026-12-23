class NotesController < ApplicationController
  def update
    game_player = Game.find(params[:game_id]).game_players.find_by(player: Current.user)
    return head :forbidden unless game_player

    head game_player.update(notes: params[:notes].to_s) ? :no_content : :unprocessable_entity
  end
end
