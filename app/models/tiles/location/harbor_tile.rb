module Tiles
  class Location
    class HarborTile < Tiles::Location
      CREATOR = "Icon by Dicky Prayudawanto".freeze
      DESCRIPTION = "Move any one of your settlements to a water hex, adjacent if possible.".freeze

      def moves_settlement? = true
      def move_terrain(hand:) = "W"

      def valid_destinations(from_row: nil, from_col: nil, board_contents:, player_order:, hand: nil, budget: nil)
        other_settlements = board_contents.adjacency_sources_for(player_order).reject { |r, c| r == from_row && c == from_col }

        adjacent = other_settlements.flat_map do |r, c|
          board_contents.buildable_neighbors(r, c, "W")
        end.uniq

        return adjacent unless adjacent.empty?

        board_contents.available_cells_of([ "W" ])
      end
    end
  end
end
