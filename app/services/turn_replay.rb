# What happened on the board since `viewer` last ended a turn, up to the last turn another player
# ended, as the hexes that changed with each move. Built from the undo snapshots (ADR-0002), which
# also hold the deck and every hand: only drawn hexes and public log messages leave here.
class TurnReplay
  def initialize(game, viewer)
    @game = game
    @viewer = viewer
  end

  def available? = last_id.present?

  # start: the hexes that take the board as it is now back to where the replay begins.
  # steps: one per move that changed the board, with the hexes it changed.
  def as_json(*)
    return { start: [], steps: [] } unless available?

    moves = window.to_a
    # Drawn once per distinct board: most log entries (picking a tile, a source) leave it alone.
    frames = moves.map { |m| m.snapshot_before["board_contents"] }.chunk_while { |a, b| a == b }
                  .flat_map { |same| [ draw(same.first) ] * same.size }
    steps = moves.each_cons(2).zip(frames.each_cons(2)).filter_map do |(move, _), (before, after)|
      hexes = changed(before, after)
      next if hexes.empty?
      { message: move.message, player: move.game_player_id, from: cell(move.from), to: cell(move.to), hexes: }
    end
    { start: changed(draw(BoardState.dump(@game.board_contents)), frames.first), steps: }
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

  # Board contents drawn as { "map-cell-3-4" => html }, on a throwaway copy with no tile in use, so
  # no meeple gets its Move/Remove popup.
  def draw(contents)
    @copy ||= Game.find(@game.id)
    @copy.current_action = { "type" => "mandatory" }
    @copy.board_contents = BoardState.load(contents)
    @copy.board = nil
    @copy.instantiate
    html = ApplicationController.render(partial: "games/board", formats: [ :html ], locals: { game: @copy })
    GameBroadcaster.split_hexes(html).first
  end

  def changed(before, after) = after.reject { |id, html| before[id] == html }.values

  # "[3, 4]" => "3-4"; nil for "supply", "set_aside" and the like.
  def cell(key) = key.to_s[/\A\[(\d+, \d+)\]\z/, 1]&.sub(", ", "-")
end
