class Scoring
  module Goals
    class Shepherds < Goal
      DESCRIPTION = "2 points for each settlement built not adjacent to an empty space of the same terrain. Scores every build."
      def score_for(game_player)
        { score: game_player.bonus_scores&.dig("shepherds").to_i }
      end

      def on_build(game_player, row, col, terrain:, phase_type:)
        no_adjacent_empty = neighbors(row, col).none? do |nr, nc|
          board_contents.empty?(nr, nc) && board_contents.terrain_at(nr, nc) == terrain
        end
        return unless no_adjacent_empty
        Award.new(points: 2, message: "#{game_player.player.handle} scored 2 points (Shepherds)")
      end
    end
  end
end
