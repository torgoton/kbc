class Scoring
  module Goals
    class Families < Goal
      DESCRIPTION = "2 points if the first 3 settlements you build in your mandatory action form a straight line (horizontally or diagonally), every turn. Only those 3 builds count: not Temple pieces, tile builds or Swamp (2 builds), and a Plateaus move doesn't change where they were built."
      def score_for(game_player)
        { score: game_player.bonus_scores&.dig("families").to_i }
      end

      # Only the first 3 mandatory builds count (Temple builds never do, nor Swamp's 2), where each
      # was built, not where Plateaus moved it.
      def on_mandatory_builds(game_player, builds:, terrain:)
        return unless builds.size == 3 && terrain != "B" && straight_line?(builds)
        Award.new(points: 2, message: "#{game_player.player.handle} scored 2 points (Families)")
      end

      private

      def straight_line?(positions)
        a, b, c = positions
        [ [ a, b, c ], [ a, c, b ], [ b, a, c ] ].any? { |p1, p2, p3| in_same_direction?(p1, p2, p3) }
      end

      def in_same_direction?(p1, p2, p3)
        BoardState::STRAIGHT_LINES.any? do |steps|
          dr1, dc1 = steps[p1[0] % 2]
          next false unless [ p1[0] + dr1, p1[1] + dc1 ] == p2
          dr2, dc2 = steps[p2[0] % 2]
          [ p2[0] + dr2, p2[1] + dc2 ] == p3
        end
      end
    end
  end
end
