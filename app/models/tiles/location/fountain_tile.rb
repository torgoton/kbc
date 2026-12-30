module Tiles
  class Location
    class FountainTile < Tiles::Location
      CREATOR = "Claude (placeholder icon)".freeze
      ACTION_MESSAGE = "%{player} must build next to exactly 1 of their settlements and no opponent's".freeze
      DESCRIPTION = "Build 1 settlement next to exactly 1 of your own settlements and next to no opponent's settlement." \
                    "<hr>When you collect a 2nd Fountain tile, you will get a Fountain Bonus tile." \
                    "<br>Fountain Bonus: Your Fountain tile builds may be on a mountain hex.".freeze

      def builds_settlement? = true
      def bonus_tile_klass = "FountainBonusTile"

      def buildable_terrain
        bonus_active?("FountainBonusTile") ? BUILDABLE_TERRAIN + [ "M" ] : BUILDABLE_TERRAIN
      end

      def valid_destinations(from_row: nil, from_col: nil, board_contents:, player_order:, hand: nil)
        mine = board_contents.adjacency_sources_for(player_order)
        board_contents.available_cells_of(buildable_terrain).select do |r, c|
          near = board_contents.neighbors(r, c)
          # Opponents' Scouts are gone by your turn, so their settlements are all there is to check.
          (near & mine).one? && near.all? { |n| [ nil, player_order ].include?(board_contents.player_at(*n)) }
        end
      end
    end
  end
end
