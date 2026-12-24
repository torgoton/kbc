# What happened on the board since `viewer` last ended a turn, up to the last turn another player
# ended, as the hexes and player panel parts that changed with each move. Built from the undo
# snapshots (ADR-0002), which also hold the deck and every hand: only drawn hexes, panels masked as
# in live play, and public log messages leave here.
class TurnReplay
  # What a replay changes in a player's panel. The header stays live: it holds the clock.
  PANEL_PARTS = %w[.score-container .player-stats .player-tiles].freeze

  def initialize(game, viewer)
    @game = game
    @viewer = viewer
  end

  def available? = last_id.present?

  # start: the hexes that take the board as it is now back to where the replay begins.
  # panels: every panel part as it was there, as { css selector => html }.
  # steps: one per move that changed anything drawn, with the hexes and panel parts it changed.
  def as_json(*)
    return { start: [], panels: {}, steps: [] } unless available?

    moves = window.to_a
    # Drawn once per distinct board: most log entries (picking a tile, a source) leave it alone.
    boards = moves.map { |m| m.snapshot_before["board_contents"] }.chunk_while { |a, b| a == b }
                  .flat_map { |same| [ draw(same.first) ] * same.size }
    frames = boards.zip(moves.map { |m| panels(m.snapshot_before) })
    steps = moves.each_cons(2).zip(frames.each_cons(2)).filter_map do |(move, _), (before, after)|
      hexes, parts = before.zip(after).map { |was, now| changed(was, now) }
      next if hexes.empty? && parts.empty?
      { message: move.message, player: move.game_player_id, from: cell(move.from), to: cell(move.to),
        hexes: hexes.values, panels: parts }
    end
    { start: changed(draw(BoardState.dump(@game.board_contents)), boards.first).values, panels: frames.first.last, steps: }
  end

  private

  def mine = @mine ||= turn_ends.where(game_player: @viewer).maximum(:id) || 0

  def last_id
    return @last_id if defined?(@last_id)
    @last_id = turn_ends.where.not(game_player: @viewer).where("moves.id > ?", mine).maximum(:id)
  end

  def turn_ends = @game.moves.where(action: "end_turn")

  def window
    @game.moves.where(id: (mine + 1)..last_id).where.not(snapshot_before: nil).order(:id)
  end

  def copy = @copy ||= Game.find(@game.id)

  # Board contents drawn as { "map-cell-3-4" => html }, on a throwaway copy with no tile in use, so
  # no meeple gets its Move/Remove popup.
  def draw(contents)
    copy.current_action = { "type" => "mandatory" }
    copy.board_contents = BoardState.load(contents)
    copy.board = nil
    copy.instantiate
    html = ApplicationController.render(partial: "games/board", formats: [ :html ], locals: { game: copy })
    GameBroadcaster.split_hexes(html).first
  end

  # Each player's panel parts at `snapshot`, as `@viewer` would have seen them then.
  def panels(snapshot)
    copy.assign_snapshot(snapshot)
    copy.instantiate
    view = GameView.new(copy)
    scores = copy.live_scores
    copy.game_players.each_with_object({}) do |player, parts|
      is_me = player.id == @viewer.id
      html = ApplicationController.render(partial: "games/game_player", formats: [ :html ],
        locals: { game: copy, player:, n: is_me ? 0 : 1, is_me:, view:, scores: })
      panel = Nokogiri::HTML5.fragment(html)
      PANEL_PARTS.each { |part| (el = panel.at_css(part)) && parts["#game_player_#{player.id} #{part}"] = el.to_html }
    end
  end

  def changed(before, after) = after.reject { |id, html| before[id] == html }

  # "[3, 4]" => "3-4"; nil for "supply", "set_aside" and the like.
  def cell(key) = key.to_s[/\A\[(\d+, \d+)\]\z/, 1]&.sub(", ", "-")
end
