class Scoring
  module Goals
    class Ambassadors < Goal
      DESCRIPTION = "1 point for each settlement built adjacent to at least 1 settlement of another player. "\
        "Can be scored EVERY build."
      def score_for(game_player)
        { score: game_player.bonus_scores&.dig("ambassadors").to_i }
      end

      def on_build(game_player, row, col, terrain:, phase_type:)
        adjacent_opponent = neighbors(row, col).any? do |nr, nc|
          p = board_contents.player_at(nr, nc)
          p && p != game_player.order
        end
        return unless adjacent_opponent
        Award.new(points: 1, message: "#{game_player.player.handle} scored 1 point (Ambassadors)")
      end
    end
  end
end
