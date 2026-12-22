module GamesHelper
  PLAYER_COLORS = %w[#ffcc00 #0055d4 #e63946 #2dc653 #9b59b6].freeze

  def player_color(order)
    PLAYER_COLORS[order] || "#888888"
  end

  # The New Game form's columns: [key, label, { "boards" => [[id, name, description]], "goals" => ..., "tasks" => ... }].
  def expansion_columns
    { "base" => { label: "Base game" } }.merge(Game::EXPANSIONS).map do |key, expansion|
      items = {
        "boards" => Game::BOARD_IDS.fetch(key).map { |id| [ id, Boards::BoardSection.label(id), nil ] },
        "goals" => scored_items(Game::GOALS_BY_EXPANSION.fetch(key, [])),
        "tasks" => scored_items(key == "crossroads" ? Game::TASKS : [])
      }
      [ key, expansion[:label], items.reject { |_, list| list.empty? } ]
    end
  end

  def scored_items(keys) = keys.map { |key| [ key, key.titleize, Scoring::SCORER_CLASSES[key]::DESCRIPTION ] }

  # "Temple, Miners": what a table's opener left out of the random picks.
  def left_out_label(game)
    GameSetup.left_out(game.setup, game.options.fetch("expansions", [])).flat_map { |kind, items|
      items.map { |item| kind == "boards" ? "board #{Boards::BoardSection.label(item)}" : item.titleize }
    }.join(", ").presence
  end

  MEEPLE_TILES = %w[BarracksTile LighthouseTile WagonTile].freeze
  # ponytail: one memo for the process, emptied whole when it outgrows the limit (~400 hexes a game,
  # a few hundred bytes each); an LRU if games outgrow it.
  HEX_MEMO = Concurrent::Map.new
  HEX_MEMO_LIMIT = 20_000

  # One hex of the board. The partial reads only the locals worked out here, so with caching on
  # (production; `bin/rails dev:cache` in development) its HTML is remembered by them and the
  # partial runs again only for a hex whose locals changed. With caching on in development, restart
  # the server after editing the hex partial: the memo outlives template reloads.
  def board_hex(game:, board_row:, board_col:, **locals)
    hex = [ board_row, board_col ]
    content = game.board.content_at(board_row, board_col)
    locals = locals.merge(board_row:, board_col:,
      blocked: !%w[l s].include?(locals[:terrain]) && warrior_blocked_hexes(game).include?(hex),
      volcano: game.volcano_hex == hex,
      ferry: game.ferry_hex == hex,
      cave: game.cave_hexes&.include?(hex) || false,
      show_popup: content.is_a?(Settlement) && (content.warrior? || content.ship? || content.wagon?) &&
        MEEPLE_TILES.include?(game.active_klass) && content.player == game.current_player&.order)
    draw = -> { render("games/hex", game:, content:, **locals) }
    return draw.call unless controller.perform_caching

    # The cell's raw state stands for content, which is built from it alone.
    key = [ game.id, game.board_contents.cell(board_row, board_col).to_a, locals ]
    HEX_MEMO.fetch(key) do
      HEX_MEMO.clear if HEX_MEMO.size >= HEX_MEMO_LIMIT
      HEX_MEMO[key] = draw.call.freeze
    end
  end

  # Asked once per page or broadcast: the board doesn't change while it is drawn.
  def warrior_blocked_hexes(game)
    (@warrior_blocked_hexes ||= {})[game.id] ||= game.board_contents.warrior_blocked_hexes
  end

  SPARK_W = 200
  SPARK_H = 50
  SPARK_PAD = 2

  # Inline-SVG line chart of each player's score at the end of every round.
  # Every line starts from 0; the top is the highest score so far. Nil until a round completes.
  def score_sparkline(game)
    history = game.score_history
    return if history.empty?

    rows = [ history.first.transform_values { 0 } ] + history
    top = [ rows.flat_map { |r| r.values }.max, 1 ].max
    x_step = (SPARK_W - 2 * SPARK_PAD).fdiv(rows.size - 1)
    lines = game.game_players.sort_by(&:order).map do |gp|
      points = rows.each_with_index.map do |row, i|
        y = SPARK_H - SPARK_PAD - row[gp.order.to_s].to_f / top * (SPARK_H - 2 * SPARK_PAD)
        "#{(SPARK_PAD + i * x_step).round(1)},#{y.round(1)}"
      end
      tag.polyline(points: points.join(" "), fill: "none", stroke: player_color(gp.order),
                   "stroke-width": 2, "vector-effect": "non-scaling-stroke")
    end
    tag.svg(safe_join(lines), class: "score-sparkline", viewBox: "0 0 #{SPARK_W} #{SPARK_H}",
            preserveAspectRatio: "none", role: "img", "aria-label": "Score by round")
  end

  # Initial clock text, server-rendered so the span isn't empty (and invisible)
  # until clock_controller connects. Must match the JS render() format exactly;
  # the controller overwrites this on connect and keeps ticking.
  def clock_display(ms)
    total_seconds = ms.abs / 1000
    format("%s%d:%02d", ms.negative? ? "-" : "", total_seconds / 60, total_seconds % 60)
  end

  def sound_paths
    @sound_paths ||= Dir[Rails.root.join("app/assets/sounds/*.ogg")].each_with_object({}) do |f, h|
      name = File.basename(f, ".ogg")
      h[name] = asset_path(File.basename(f))
    end
  end
end
