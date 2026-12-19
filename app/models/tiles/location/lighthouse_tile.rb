module Tiles
  class Location
    class LighthouseTile < Tiles::Location
      CREATOR = "Icon by franc11s".freeze
      ACTION_MESSAGE = "%{player} must place, move, or remove their ship".freeze
      DESCRIPTION = "Place adjacent to one of your settlements, move (up to 3 hexes), or remove your ship.".freeze

      def places_meeple? = true
      def meeple_kind    = "ship"
      def phase_class = TurnPhase::MeepleMovementPhase
      def phase_args(game:, type:) = { action_type: type, klass_name:, budget: 3, moves: 0 }

      def on_pickup(game_player:)
        game_player.add_ships!(1)
      end

      def activatable?(player_order:, board_contents:, hand: nil, supply: Hash.new(0))
        valid_destinations(board_contents:, player_order:, supply:).any?
      end

      # No from_row/from_col: placement hexes + own ship hex (for popup triggering).
      # With from_row/from_col: the single move step — adjacent empty water hexes.
      def valid_destinations(from_row: nil, from_col: nil, board_contents:, player_order:, hand: nil, supply: Hash.new(0))
        if from_row && from_col
          board_contents.neighbors_where(from_row, from_col) do |nr, nc|
            board_contents.available_for_building?(nr, nc) && board_contents.terrain_at(nr, nc) == "W"
          end
        else
          ships = board_contents.ships_for(player_order)
          placement = supply["ship"] > 0 ? placement_hexes(board_contents:, player_order:) : []
          (placement + ships).uniq
        end
      end

      private

      def placement_hexes(board_contents:, player_order:)
        board_contents.adjacency_sources_for(player_order).flat_map do |r, c|
          board_contents.neighbors_where(r, c) do |nr, nc|
            board_contents.available_for_building?(nr, nc) && board_contents.terrain_at(nr, nc) == "W"
          end
        end.uniq
      end
    end
  end
end
