class AddNotesToGamePlayers < ActiveRecord::Migration[8.1]
  def change
    add_column :game_players, :notes, :text
  end
end
