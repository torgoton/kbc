module Tiles
  class Location
    class BarracksTile < Tiles::Location
      CREATOR = "Icon by Anton Gajdosik".freeze
      ACTION_MESSAGE = "%{player} must place or remove a warrior".freeze
      DESCRIPTION = "Place adjacent to one of your settlements, or remove a warrior, which stops anything from being placed adjacent to it.".freeze

      def places_meeple? = true
      def meeple_kind    = "warrior"
      def phase_class = TurnPhase::MeepleActionPhase
      def phase_args(game:, type:) = { action_type: type, klass_name: }

      def on_pickup(game_player:)
        game_player.add_warriors!(2)
      end

      def activatable?(player_order:, board_contents:, hand: nil, supply: Hash.new(0))
        valid_destinations(board_contents:, player_order:, supply:).any?
      end

      def valid_destinations(from_row: nil, from_col: nil, board_contents:, player_order:, hand: nil, supply: Hash.new(0))
        placement = supply["warrior"] > 0 ? placement_hexes(board_contents:, player_order:) : []
        removal = board_contents.warriors_for(player_order)
        (placement + removal).uniq
      end

      private

      def placement_hexes(board_contents:, player_order:)
        board_contents.adjacency_sources_for(player_order).flat_map do |r, c|
          board_contents.neighbors_where(r, c) do |nr, nc|
            board_contents.available_for_building?(nr, nc) && BUILDABLE_TERRAIN.include?(board_contents.terrain_at(nr, nc))
          end
        end.uniq
      end
    end
  end
end
