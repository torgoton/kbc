module Tiles
  class Nomad
    class SwordTile < Tiles::Nomad
      CREATOR = "Icon by Muhammad Naufal Subhiansyah".freeze
      DESCRIPTION = "Remove one settlement from each opponent.".freeze

      def phase_class = TurnPhase::TargetedRemovalPhase

      # A settlement to remove from each opponent who has one.
      def phase_args(game:, type:)
        opponents = game.game_players
          .reject { |gp| gp == game.current_player }
          .select { |gp| game.board_contents.settlements_for(gp.order).any? }
          .map(&:order)
          .sort
        return "No opponents with settlements" if opponents.empty?
        { action_type: type, klass_name:, pending_orders: opponents }
      end

      def sword_tile? = true

      def action_message(player_handle:, terrain_names:, hand: nil)
        "#{player_handle} must select a settlement to remove"
      end

      def activatable?(player_order:, board_contents:, hand: nil, supply: Hash.new(0))
        # Activatable if any opponent has settlements; full validation done in select_action
        true
      end
    end
  end
end
