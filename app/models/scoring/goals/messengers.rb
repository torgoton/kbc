class Scoring
  module Goals
    class Messengers < Goal
      DESCRIPTION = "2 points for each hex in the shortest path between the 2 connected settlements separated by the longest distance, including both ends."
      def score_for(game_player)
        hexes = connected_components(game_player.order).map { |c| diameter_hexes(c) }.max.to_i
        { score: hexes * 2 }
      end

      private

      # Hexes on the straight board path (ends included) between the two most distant settlements of a component.
      def diameter_hexes(component)
        component.product(component).map { |a, b| BoardState.distance(a, b) }.max + 1
      end
    end
  end
end
