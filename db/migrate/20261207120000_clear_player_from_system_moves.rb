# Log entries were saved against a player who didn't make them, so the log showed the wrong color.
class ClearPlayerFromSystemMoves < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      UPDATE moves SET game_player_id = NULL
      WHERE action IN ('begin_silo_round', 'begin_volcano_round', 'end_game', 'canoe_log')
         OR (action = 'resign' AND NOT deliberate)
    SQL

    # A claimed victory is the claimant's entry, not the flagged player's.
    execute <<~SQL
      UPDATE moves SET game_player_id = game_players.id
      FROM game_players JOIN users ON users.id = game_players.user_id
      WHERE game_players.game_id = moves.game_id AND moves.action = 'resign'
        AND right(moves.message, length(users.handle) + 17) = ' ' || users.handle || ' claimed victory'
    SQL
  end

  # The old player ids are not worth restoring.
  def down
  end
end
