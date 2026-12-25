# What an ended game dealt, kept in Game#options["copy"] of a table that plays it again.
# Game#start takes these instead of drawing; the deck order, seats and hands are still random.
module GameCopy
  module_function

  # nil unless the game has ended and everything it dealt is still on record.
  def from(game)
    return unless game.completed? && game.boards&.size == 4 && game.goals.present?
    return if game.native_soil? && !game.native_soil
    return if game.goals.include?("scouts") && !game.removed_terrain
    tiles = game.moves.find_by(action: "populate_boards")&.payload&.fetch("tiles", nil)
    return unless tiles

    { "of" => game.id, "boards" => game.boards, "goals" => game.goals, "tasks" => game.tasks,
      "decree" => game.decree, "removed_terrain" => game.removed_terrain, "tiles" => tiles }
  end

  # The options of a table that plays `game` again, or nil when it can't be.
  def options(game)
    copy = from(game)
    return unless copy
    game.options.slice("expansions", "nomads_sword", "temple")
      .merge({ "decree" => copy.dig("decree", "name"), "copy" => copy }.compact)
  end
end
