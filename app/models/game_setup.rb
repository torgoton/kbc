# What the opener chose for a table's boards, goals and tasks, kept in Game#options["setup"]
# (absent = everything random):
#   "name"   => "Custom", or the preset's name
#   "boards" => one [board id, 1 if rotated] per quadrant; nil = random
#   "goals"  => 3 goal keys; nil = random
#   "tasks"  => nil = the standard rule (1 per Crossroads board), else up to 4 task keys or "random"
#   "pool"   => what the random slots draw from: { "boards" => ids, "goals" => keys, "tasks" => keys }.
#               Every New Game table has one unless nothing was picked or left out. With a pool, "tasks"
#               are the chosen tasks only, and random ones are added up to 1 per Crossroads board.
#               Without (presets, older tables), the checked expansions are the pool.
module GameSetup
  CUSTOM = "Custom".freeze
  RANDOM = "random".freeze
  TASK_SLOTS = 4
  NEEDED = { "boards" => 4, "goals" => 3 }.freeze

  module_function

  # Always a setup a game can start with: unknown and repeated picks become random slots.
  def clean(name:, boards: nil, goals: nil, tasks: nil, pool: nil)
    return clean_with_pool(name, boards, goals, tasks, pool) if pool

    {
      "name" => name,
      "boards" => clean_boards(boards),
      "goals" => slots(goals, 3) { |goal| goal if Game::ALL_GOALS.include?(goal) },
      "tasks" => (clean_tasks(tasks) unless tasks.nil?)
    }
  end

  # What the New Game form chose. Only expansions that are on add to the pool; anything can be picked by hand.
  # nil when nothing was picked or left out: an ordinary random game.
  def from_params(raw, expansions)
    picks = raw.permit(goals: [], tasks: [], boards: [ :id, :rotated ], pool: { boards: [], goals: [], tasks: [] }).to_h
    boards = picks["boards"].is_a?(Hash) ? picks["boards"] : {}
    pool = picks["pool"].is_a?(Hash) ? picks["pool"] : {}
    offered = offered(expansions)
    pool = offered.to_h { |kind, items| [ kind, items.select { |item| as_list(pool[kind]).include?(item.to_s) } ] }
    setup = clean(name: CUSTOM, pool:, goals: picks["goals"], tasks: picks["tasks"],
      boards: Array.new(4) { |i| boards[i.to_s]&.values_at("id", "rotated") })
    setup unless pool == offered && setup.values_at("boards", "goals", "tasks").all? { |picked| picked.compact.empty? }
  end

  # Everything the base game and these expansions have to choose from.
  def offered(expansions)
    from = [ "base", *expansions ]
    {
      "boards" => Game::BOARD_IDS.values_at(*from).compact.flatten,
      "goals" => Game::GOALS_BY_EXPANSION.values_at(*from).compact.flatten,
      "tasks" => from.include?("crossroads") ? Game::TASKS : []
    }
  end

  # What these expansions offer that the pool leaves out, by kind.
  def left_out(setup, expansions)
    return {} unless setup&.key?("pool")
    offered(expansions).to_h { |kind, items| [ kind, items - setup["pool"][kind] ] }
  end

  # Why a game can't be drawn from the pool, or nil.
  def shortage(setup)
    return unless setup&.key?("pool")
    picked = { "boards" => setup["boards"].compact.map(&:first), "goals" => setup["goals"].compact }
    missing = NEEDED.filter_map do |kind, needed|
      short = needed - (setup["pool"][kind] | picked[kind]).size
      "#{short} more #{kind.singularize.pluralize(short)}" if short.positive?
    end
    "Pick #{missing.to_sentence}" if missing.any?
  end

  # How the New Game form starts: the picks to lock in, and whether tasks are switched off (a setup without a pool).
  def picks(setup)
    setup ||= clean(name: CUSTOM)
    {
      "boards" => setup["boards"],
      "goals" => setup["goals"].compact,
      "tasks" => Array(setup["tasks"]) - [ RANDOM ],
      "noTasks" => !setup.key?("pool") && setup["tasks"] == []
    }
  end

  def clean_with_pool(name, boards, goals, tasks, pool)
    pool = { "boards" => Game::BOARD_IDS.values.flatten, "goals" => Game::ALL_GOALS, "tasks" => Game::TASKS }
      .to_h { |kind, known| [ kind, known & as_list(pool[kind]) ] }
    {
      "name" => name,
      "boards" => clean_boards(boards),
      "goals" => slots(goals, 3) { |goal| goal if Game::ALL_GOALS.include?(goal) },
      "tasks" => (as_list(tasks) & Game::TASKS).first(TASK_SLOTS),
      "pool" => pool
    }
  end

  def clean_boards(raw)
    used = []
    slots(raw, 4) do |id, rotated|
      id = Integer(id, exception: false)
      next unless Game::BOARD_IDS.values.flatten.include?(id) && used.exclude?(id)
      used << id
      [ id, rotated.to_s == "1" ? 1 : 0 ]
    end
  end

  def clean_tasks(raw)
    picks = as_list(raw).select { |task| task == RANDOM || Game::TASKS.include?(task) }.first(TASK_SLOTS)
    picks.each_with_index.map { |task, i| picks.index(task) == i ? task : RANDOM }
  end

  def slots(raw, count)
    picks = as_list(raw)
    kept = Array.new(count) { |i| yield picks[i] }
    kept.each_with_index.map { |pick, i| pick if kept.index(pick) == i }
  end

  def as_list(raw) = raw.is_a?(Array) ? raw : []
end
