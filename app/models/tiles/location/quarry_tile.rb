module Tiles
  class Location
    class QuarryTile < Tiles::Location
      CREATOR = "Icon by Maan Icons".freeze
      DESCRIPTION = "Build 1 or 2 stone walls on empty terrain hexes of the same type as your played terrain card, adjacent to at least one of your settlements.".freeze

      def places_wall? = true
      def uses_played_terrain? = true

      def valid_destinations(from_row: nil, from_col: nil, board_contents:, player_order:, hand: nil)
        terrain = hand
        return [] unless terrain

        settlements = board_contents.adjacency_sources_for(player_order)
        settlements.flat_map do |r, c|
          board_contents.neighbors_where(r, c) do |nr, nc|
            board_contents.available_for_building?(nr, nc) && board_contents.terrain_at(nr, nc) == terrain
          end
        end.uniq
      end

      def activatable?(player_order:, board_contents:, hand: nil, supply: Hash.new(0))
        valid_destinations(board_contents:, player_order:, hand:).any?
      end

      def action_message(player_handle:, terrain_names:, hand: nil)
        terrain = terrain_phrase(hand, terrain_names)
        terrain ? "#{player_handle} must place a stone wall on a #{terrain} hex" : "#{player_handle} must place a stone wall"
      end
    end
  end
end
