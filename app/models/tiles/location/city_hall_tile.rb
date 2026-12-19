module Tiles
  class Location
    class CityHallTile < Tiles::Location
      CREATOR = "Icon by Chris Schumann".freeze
      DESCRIPTION = "Place your City Hall on 7 connected hexes, adjacent to at least one of your settlements. Usable only once.".freeze

      def places_city_hall? = true
      def phase_class = TurnPhase::CityHallPhase
      def phase_args(game:, type:) = { action_type: type, klass_name: }

      def on_pickup(game_player:)
        game_player.add_city_halls!(1)
      end

      def activatable?(player_order:, board_contents:, hand: nil, supply: Hash.new(0))
        supply["city_hall"].to_i > 0 && valid_destinations(board_contents:, player_order:, supply:).any?
      end

      def valid_destinations(from_row: nil, from_col: nil, board_contents:, player_order:, hand: nil, supply: Hash.new(0))
        return [] if supply["city_hall"].to_i < 1

        board_contents.cells.select { |r, c| valid_center?(r, c, board_contents:, player_order:) }
      end

      def action_message(player_handle:, terrain_names:, hand: nil)
        "#{player_handle} must place their City Hall"
      end

      def cluster_hexes(center_row, center_col, board_contents)
        neighbors = board_contents.neighbors(center_row, center_col)
        [ [ center_row, center_col ] ] + neighbors
      end

      private

      def valid_center?(row, col, board_contents:, player_order:)
        return false unless buildable_and_empty?(row, col, board_contents:)

        neighbors = board_contents.neighbors(row, col)
        return false unless neighbors.size == 6
        return false unless neighbors.all? { |nr, nc| buildable_and_empty?(nr, nc, board_contents:) }

        cluster = Set.new([ [ row, col ] ] + neighbors)
        neighbors.any? do |nr, nc|
          board_contents.neighbors(nr, nc).any? do |or_, oc|
            !cluster.include?([ or_, oc ]) && board_contents.adjacency_sources_for(player_order).include?([ or_, oc ])
          end
        end
      end

      def buildable_and_empty?(row, col, board_contents:)
        board_contents.available_for_building?(row, col) && BUILDABLE_TERRAIN.include?(board_contents.terrain_at(row, col))
      end
    end
  end
end
