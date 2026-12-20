module Tiles
  class Bonus
    class RefugeBonusTile < Tiles::Bonus
      CREATOR = "Claude (placeholder icon)".freeze
      DESCRIPTION = "Move one of your settlements in a straight line to the nearest suitable hex, " \
                    "jumping over any occupied or unsuitable hexes.".freeze
      CLASS_DESCRIPTION = "Bonus Tile - Awarded with the 2nd Refuge. Selectable from the turn after you acquire it.".freeze

      include Tiles::MovesFromSource

      def class_description = CLASS_DESCRIPTION

      # Along each of the 6 straight lines, the first empty buildable hex.
      def valid_destinations(from_row: nil, from_col: nil, board_contents:, player_order: nil, hand: nil, budget: nil)
        return [] if from_row.nil? || from_col.nil?
        BoardState::STRAIGHT_LINES.filter_map do |steps|
          r, c = from_row, from_col
          loop do
            dr, dc = steps[r % 2]
            prev = r
            r += dr
            c += dc
            break nil unless board_contents.in_bounds?(r, c, from: prev)
            break [ r, c ] if board_contents.buildable_at?(r, c, BUILDABLE_TERRAIN)
          end
        end
      end
    end
  end
end
