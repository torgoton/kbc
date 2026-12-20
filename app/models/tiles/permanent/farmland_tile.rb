module Tiles
  class Permanent
    class FarmlandTile < Tiles::Permanent
      CREATOR = "Claude".freeze
      DESCRIPTION = "Build on Farmland. MUST be adjacent to one of your settlements. Optional, once per turn.".freeze

      def build_terrain = "H"
      def builds_settlement? = true

      # Unlike other terrain tiles there is no "anywhere" fallback: no adjacent farmland, no action.
      def valid_destinations(from_row: nil, from_col: nil, board_contents:, player_order:, hand: nil, supply: Hash.new(0), budget: nil)
        board_contents.adjacency_sources_for(player_order).flat_map do |row, col|
          board_contents.buildable_neighbors(row, col, build_terrain)
        end.uniq
      end
    end
  end
end
