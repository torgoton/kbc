class Scoring
  module Goals
    # A goal is scored at the end of the game from the board (score_for), and some are also earned
    # during play. Those declare the moments they care about by overriding a hook; the engine asks
    # each active goal and applies whatever Award comes back. A hook never changes anything itself.
    class Goal < Scoring::Scorer
      # What a goal earns at a moment: +points+ added to its bonus score, +supply+ keys to merge into
      # the player's supply (what it needs to remember), or a +claim+ of a row marker (Mayors), which
      # also costs the player a settlement from supply.
      Award = Data.define(:points, :message, :supply, :claim) do
        def initialize(points:, message:, supply: {}, claim: nil) = super
      end

      # A piece was placed on (row, col): a settlement, warrior, ship, wagon or City Hall hex.
      # +terrain+ is the terrain it was built on; +phase_type+ names the Sub-phase that built it.
      def on_build(game_player, row, col, terrain:, phase_type:) = nil

      # A build or move of a piece changed the settlements on +row+.
      def on_row_changed(game_player, row) = nil

      # The mandatory action's builds are in, as +builds+ made with +terrain+ (nil until chosen).
      def on_mandatory_builds(game_player, builds:, terrain:) = nil
    end
  end
end
