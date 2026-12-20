class Scoring
  module Goals
    class Mayors < Goal
      DESCRIPTION = "4 points for each of your settlements that marks a row (4 or more of yours on a row nobody had marked)."
      def score_for(game_player)
        { score: Array(game_player.supply["mayors"]).size * 4 }
      end

      # A build or move leaving 4+ of your settlements on a row nobody has marked turns a settlement
      # from your supply into that row's marker (scores 4 at the end).
      def on_row_changed(game_player, row)
        return unless game_player.settlements_remaining?
        players = @game.game_players.map { |gp| gp.id == game_player.id ? game_player : gp }
        return if players.any? { |gp| Array(gp.supply["mayors"]).include?(row) }
        return if settlements_for(game_player.order).count { |r, _| r == row } < 4
        Award.new(points: 0, message: "#{game_player.player.handle} claims Mayor of row #{row}",
                  supply: { "mayors" => Array(game_player.supply["mayors"]) + [ row ] }, claim: row)
      end
    end
  end
end
