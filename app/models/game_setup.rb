# What the opener chose for a table's boards, goals and tasks, kept in Game#options["setup"]
# (absent = everything random):
#   "name"   => "Custom", or the preset's name
#   "boards" => one [board id, 1 if rotated] per quadrant; nil = random
#   "goals"  => 3 goal keys; nil = random
#   "tasks"  => nil = the standard rule (1 per Crossroads board), else up to 4 task keys or "random"
module GameSetup
  CUSTOM = "Custom".freeze
  RANDOM = "random".freeze
  TASK_SLOTS = 4

  module_function

  # Always a setup a game can start with: unknown and repeated picks become random slots.
  def clean(name:, boards: nil, goals: nil, tasks: nil)
    {
      "name" => name,
      "boards" => clean_boards(boards),
      "goals" => slots(goals, 3) { |goal| goal if Game::ALL_GOALS.include?(goal) },
      "tasks" => (clean_tasks(tasks) unless tasks.nil?)
    }
  end

  # The form's choice: "" = Random (nil), "custom" with its picks, or a preset's id (nil if it's gone).
  def from_params(raw)
    return GamePreset.find_by(id: raw[:choice].to_s)&.setup unless raw[:choice] == "custom"

    picks = raw.permit(:task_mode, goals: [], tasks: [], boards: [ :id, :rotated ]).to_h
    boards = picks["boards"].is_a?(Hash) ? picks["boards"] : {}
    clean(name: CUSTOM,
      boards: Array.new(4) { |i| boards[i.to_s]&.values_at("id", "rotated") },
      goals: picks["goals"],
      tasks: (Array(picks["tasks"]) if picks["task_mode"] == "choose"))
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
