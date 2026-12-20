class Scoring
  module Goals
    class Rovers < Goal
      DESCRIPTION = "1 point for each board section you build on during your turn."
      def score_for(game_player)
        { score: game_player.bonus_scores&.dig("rovers").to_i }
      end

      # The first build in each board section during your own turn (not Canoe or Silo).
      def on_build(game_player, row, col, terrain:, phase_type:)
        return if %w[canoe silo].include?(phase_type)
        section = row / 10 * 2 + col / 10
        built_in = game_player.supply["rovers"] || []
        return if built_in.include?(section)
        Award.new(points: 1, message: "#{game_player.player.handle} scored 1 point (Rovers)",
                  supply: { "rovers" => built_in + [ section ] })
      end
    end
  end
end
