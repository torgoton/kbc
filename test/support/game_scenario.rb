# Test-owned DSL for driving games at the domain layer. Tests speak only to
# this class (setup, actions, queries); it delegates to the real domain entry
# points. When a refactor moves those internals, re-point this class and the
# scenario suites stay unchanged.
class GameScenario
  class IllegalMove < StandardError; end

  # Fixed board sections (same set as game_replayer_test's known state) so
  # every scenario sees an identical map.
  DEFAULT_BOARDS = [ [ 1, 0 ], [ 5, 0 ], [ 0, 0 ], [ 4, 0 ] ].freeze
  DEFAULT_DECK = %w[T G C D F].freeze
  DEFAULT_HAND = "G".freeze

  attr_reader :game

  def initialize(players: 2, boards: DEFAULT_BOARDS, deck: DEFAULT_DECK,
                 goals: [], tasks: [], hands: {})
    @game = Game.create!(
      state: "playing",
      boards: boards.map(&:dup),
      board_contents: BoardState.new,
      deck: deck.dup,
      discard: [],
      goals: goals,
      tasks: tasks,
      mandatory_count: Game::MANDATORY_COUNT,
      move_count: 0,
      current_action: { "type" => "mandatory" }
    )
    players.times { |order| create_player(order, hands.fetch(order, DEFAULT_HAND)) }
    @game.update!(current_player: game_player(0))
  end

  # --- actions (domain intent; raise IllegalMove when the rules forbid it) ---

  def build_settlement(at:)
    perform { |engine| engine.click(Coordinate.new(*at)) }
  end

  def undo
    perform { |engine| engine.undo_last_move }
  end

  def end_turn
    perform { |engine| engine.end_turn }
  end

  def undo_allowed?
    fresh_board
    TurnEngine.new(@game).undo_allowed?
  end

  # Activate a held tile's action (e.g. :resettlement, :paddock). The player
  # must already hold the corresponding tile.
  def activate_tile(type)
    perform { |engine| engine.select_action(type.to_s) }
  end

  # Draw a card and enter the Fort tile's build phase on the drawn terrain.
  def activate_fort_tile
    perform { |engine| engine.activate_fort_tile }
  end

  # Activate a held Cathedral tile with its modal choice: "add" or "build".
  # Uses a :special tile through TurnEngine#activate_tile (Outpost, Fort, Cathedral, Bazaar, Spy Network).
  def activate_special_tile(tile_klass, copy: nil, mode: nil, via: nil)
    perform { |engine| engine.activate_tile(tile_klass, copy, mode, via) }
  end

  def activate_cathedral(mode)
    perform { |engine| engine.activate_cathedral(mode) }
  end

  def end_tile_action
    perform { |engine| engine.end_tile_action }
  end

  # Hand a player an unused Cathedral tile with a given count (direct setup).
  def give_cathedral(player, count:, used: false)
    give_tile(player, "CathedralTile", from: [ 0, 0 ], used: used)
    gp = game_player(player)
    gp.supply["cathedral"] = count
    gp.save!
  end

  def tile_action_endable?
    fresh_board
    TurnEngine.new(@game).tile_action_endable?
  end

  # Bazaar: copy another held tile's action (mode picks Cathedral's "add" or "build").
  def activate_bazaar(klass, mode = nil)
    perform { |engine| engine.activate_bazaar(klass, mode) }
  end

  # Spy Network: use a tile of the opponent to the right (via: "BazaarTile" to go through their Bazaar).
  def activate_spy(klass, mode = nil, via: nil)
    perform { |engine| engine.activate_spy(klass, mode, via) }
  end

  def give_cathedral_count(player, count)
    gp = game_player(player)
    gp.supply["cathedral"] = count
    gp.save!
  end

  # Put a Scout on the board directly (setup, no rules applied).
  def place_scout_for(player, at:)
    mutate_board { |contents| contents.place_scout(*at, player) }
  end

  def bazaar_entry_labels(player)
    fresh_board
    TurnEngine.new(@game).bazaar_entries(game_player(player)).map { |e| e[:label] }
  end

  # The Bazaar popup's entries as [klass, mode] pairs.
  def bazaar_entries(player)
    fresh_board
    TurnEngine.new(@game).bazaar_entries(game_player(player)).map { |e| [ e[:klass], e[:mode] ] }
  end

  # The Spy Network popup's entries as [klass, mode, via] triples.
  def spy_entries(player)
    @game.reload
    fresh_board
    TurnEngine.new(@game).spy_entries(game_player(player)).map { |e| [ e[:klass], e[:mode], e[:via] ] }
  end

  # --- Silo ---

  HARVEST_BOARDS = [ [ 20, 0 ], [ 21, 0 ], [ 5, 0 ], [ 0, 0 ] ].freeze

  def silos(player)
    fresh_board
    @game.silos_for(player)
  end

  # Serialized current phase, e.g. {"type" => "silo", "silo" => 1, "of" => 2, ...}.
  def phase
    @game.reload.turn_phase.serialize
  end

  # Answer the Silo prompt: "build", "move" or "skip".
  def silo_choice(mode)
    perform { |engine| engine.silo_choice(mode) }
  end

  def confirm_canoe
    perform { |engine| engine.confirm_canoe }
  end

  def skip_canoe
    perform { |engine| engine.skip_canoe }
  end

  def turn_state
    fresh_board
    TurnEngine.new(@game).turn_state
  end

  def turn_endable?
    fresh_board
    TurnEngine.new(@game).turn_endable?
  end

  def current_order
    @game.reload.current_player&.order
  end

  # Trigger the end of the game and finish the last player's turn, as in game_end_test.
  def finish_final_round
    @game.update!(end_trigger_count: 1)
    make_current(@game.game_players.count - 1)
    set_mandatory(0)
    end_turn
  end

  def tile_used?(player, klass)
    held_tiles(player, klass: klass).first["used"]
  end

  def place_scout(at:)
    perform { |engine| engine.click(Coordinate.new(*at)) }
  end

  def scouts(player)
    @game.board_contents.scouts_for(player)
  end

  def moves
    @game.moves.order(:order)
  end

  def cathedral_count(player)
    game_player(player).cathedral_count
  end

  # Activate a held Outpost tile, skipping the adjacency requirement for the
  # current mandatory (or tile-build) action.
  def activate_outpost
    perform { |engine| engine.activate_outpost }
  end

  def select_settlement(at:)
    perform { |engine| engine.click(Coordinate.new(*at)) }
  end

  # One step of a stepped settlement move (resettlement, paddock, etc.).
  def move_step(to:)
    perform { |engine| engine.click(Coordinate.new(*to)) }
  end

  # Select an on-board wagon/ship before moving it step by step.
  def select_meeple(at:)
    perform { |engine| engine.select_meeple(Coordinate.new(*at)) }
  end

  # One step of a stepped wagon/ship move (or the initial placement).
  def move_meeple_step(to:)
    perform { |engine| engine.click(Coordinate.new(*to)) }
  end

  # Place a stone wall (QuarryTile).
  def place_wall(at:)
    perform { |engine| engine.click(Coordinate.new(*at)) }
  end

  # Place a City Hall cluster centered on `at:` (CityHallTile).
  def place_city_hall(at:)
    perform { |engine| engine.click(Coordinate.new(*at)) }
  end

  # --- setup (direct state construction; no rules applied) ---

  def place_tile(klass, at:, qty: 2)
    mutate_board { |contents| contents.place_tile(*at, klass, qty) }
  end

  def place_settlement(player, at:)
    mutate_board { |contents| contents.place_settlement(*at, player) }
  end

  def place_city_hall_hex(player, at:)
    mutate_board { |contents| contents.place_city_hall_hex(*at, player) }
  end

  def place_wagon(player, at:)
    mutate_board { |contents| contents.place_wagon(*at, player) }
  end

  def place_ship(player, at:)
    mutate_board { |contents| contents.place_ship(*at, player) }
  end

  def place_warrior(player, at:)
    mutate_board { |contents| contents.place_warrior(*at, player) }
  end

  def give_tile(player, klass, from:, used: false)
    gp = game_player(player)
    gp.restore_tile!(klass, from: Coordinate.new(*from).to_key, used: used)
    gp.save!
  end

  # Make a given player the current player (e.g. to drive an opponent's turn,
  # such as a Sword removal). Direct state construction; no turn accounting.
  def make_current(player)
    @game.update!(current_player: game_player(player))
  end

  # Set a player's remaining settlement supply (e.g. to 1, so the next build is
  # their last and triggers the end of the game).
  def set_settlements(player, count)
    gp = game_player(player)
    gp.supply["settlements"] = count
    gp.save!
    @game.reload
  end

  # Set how many mandatory builds remain this turn (e.g. to 1 so a single build
  # completes the turn, or 0 so the turn can end immediately).
  def set_mandatory(count)
    @game.update!(mandatory_count: count)
  end

  def give_warriors(player, qty)
    gp = game_player(player)
    gp.add_warriors!(qty)
    gp.save!
    @game.reload
  end

  def give_city_halls(player, qty)
    gp = game_player(player)
    gp.add_city_halls!(qty)
    gp.save!
    @game.reload
  end

  # --- actions ---

  # Remove a warrior/wagon/ship meeple the current player owns (e.g. via
  # BarracksTile). Counterpart to move_meeple_step's placement path.
  def remove_meeple(at:)
    perform { |engine| engine.remove_meeple(Coordinate.new(*at)) }
  end

  # Remove an opponent's settlement (e.g. via Nomad::SwordTile's targeted
  # removal phase), returning it to their supply.
  def remove_settlement(at:)
    perform { |engine| engine.click(Coordinate.new(*at)) }
  end

  # --- queries ---

  def owner_at(at)
    @game.board_contents.player_at(*at)
  end

  def meeple_at(at)
    @game.board_contents.meeple_at(*at)
  end

  def warriors_remaining(player)
    game_player(player).warriors_remaining
  end

  def hand(player)
    game_player(player).hand
  end

  def stone_walls
    @game.stone_walls
  end

  def wall_at?(at)
    @game.board_contents.tile_klass(*at) == "Wall"
  end

  def city_hall_at?(at)
    @game.board_contents.city_hall_at?(*at)
  end

  def city_halls_remaining(player)
    game_player(player).city_halls_remaining
  end

  def holds_tile?(player, klass: nil, from: nil)
    from = Coordinate.new(*from).to_key if from.is_a?(Array)
    game_player(player).holds_tile?(klass: klass, from: from)
  end

  # Raw held-tile hashes (klass/from/used), optionally filtered by klass.
  def held_tiles(player, klass: nil)
    tiles = game_player(player).tiles || []
    klass ? tiles.select { |t| t["klass"] == klass } : tiles
  end

  def tile_qty(at)
    @game.board_contents.tile_qty(*at)
  end

  def neighbors(at)
    @game.board_contents.neighbors(*at)
  end

  def terrain_at(at)
    fresh_board.terrain_at(*at)
  end

  def legal_builds(player)
    @game.legal_builds(game_player(player))
  end

  # The hexes highlighted as valid build/action destinations for the current
  # player's active phase (mirrors TurnEngine#buildable_cells, used by the UI).
  def buildable_cells
    fresh_board
    TurnEngine.new(@game).buildable_cells
  end

  def score_for(goal, player)
    fresh_board
    @game.score_for(goal, game_player(player))
  end

  def usable_tiles(player)
    game_player(player).usable_tiles.map { |t| t["klass"] }
  end

  def available_tile_actions(player)
    fresh_board
    @game.available_tile_actions(game_player(player)).map { |t| t["klass"] }
  end

  def settlements_remaining(player)
    game_player(player).settlements_remaining
  end

  # Rows the player has claimed with a Mayor marker.
  def mayor_rows(player)
    game_player(player).supply["mayors"] || []
  end

  def give_mayor_row(player, row)
    gp = game_player(player)
    gp.supply["mayors"] = (gp.supply["mayors"] || []) + [ row ]
    gp.save!
  end

  def mandatory_remaining
    @game.mandatory_count
  end

  # How many players have triggered the end of the game (0 until someone builds
  # their last settlement; the game ends once the last player finishes a turn
  # while this is positive).
  def end_trigger_count
    @game.end_trigger_count
  end

  def state
    @game.reload.state
  end

  # Deterministic on a fixed board: scans row-major for empty hexes of the
  # given terrain.
  def empty_hexes(terrain, count)
    board = fresh_board
    spots = []
    20.times do |row|
      20.times do |col|
        next unless board.terrain_at(row, col) == terrain
        next unless @game.board_contents.empty?(row, col)
        spots << [ row, col ]
        return spots if spots.size >= count
      end
    end
    spots
  end

  # An empty hex (not itself one of `terrains`) whose neighbors do (or
  # don't) include a hex of `terrains`. Used by goal tracers that score
  # settlements by adjacency to a terrain type (fishermen, miners, workers,
  # ...). `terrains` may be a single terrain string or an array.
  def empty_hex_adjacent_to(terrains, adjacent: true)
    terrains = Array(terrains)
    board = fresh_board
    20.times do |row|
      20.times do |col|
        next if terrains.include?(board.terrain_at(row, col))
        next unless @game.board_contents.empty?(row, col)
        has_neighbor = @game.board_contents.neighbors(row, col).any? { |r, c| terrains.include?(board.terrain_at(r, c)) }
        return [ row, col ] if has_neighbor == adjacent
      end
    end
    nil
  end

  # `count` distinct empty hexes (not on `terrain`) that are all adjacent to
  # the same hex of `terrain`. Used by goal tracers that test multiple
  # settlements near a single special hex (castles, ...).
  def empty_hexes_adjacent_to(terrain, count)
    board = fresh_board
    20.times do |row|
      20.times do |col|
        next unless board.terrain_at(row, col) == terrain
        candidates = @game.board_contents.neighbors(row, col).select do |r, c|
          board.terrain_at(r, c) != terrain && @game.board_contents.empty?(r, c)
        end
        return candidates.first(count) if candidates.size >= count
      end
    end
    nil
  end

  # All empty hexes on a buildable terrain, row-major.
  def empty_buildable_hexes
    board = fresh_board
    spots = []
    20.times do |row|
      20.times do |col|
        next unless Tiles::Tile::BUILDABLE_TERRAIN.include?(board.terrain_at(row, col))
        next unless @game.board_contents.empty?(row, col)
        spots << [ row, col ]
      end
    end
    spots
  end

  # `count` empty, buildable hexes forming a connected chain (each adjacent
  # to the previous), none of which appear in `excluding`. Used by goal
  # tracers that score connected settlement groups (citizens, merchants,
  # ...); pass `excluding` (a chain plus its neighbors) to find a second,
  # separate chain.
  def connected_empty_hexes(count, excluding: [])
    empty_buildable_hexes.each do |start|
      next if excluding.include?(start)
      chain = extend_chain([ start ], count - 1, excluding)
      return chain if chain
    end
    nil
  end

  # A connected chain of empty, buildable hexes (up to `max_length` long)
  # whose neighbors collectively touch exactly `count` distinct hexes whose
  # terrain is in `terrains`. Used by goal tracers that score connected
  # settlement groups by the number of distinct special hexes they're
  # adjacent to (merchants, ...). If `require_redundant` is true, the chain
  # must additionally have at least one of those `count` specials adjacent
  # to 2+ of its hexes (two distinct connections to the same location).
  def connected_empty_hexes_with_specials(terrains, count, max_length: 6, require_redundant: false)
    terrains = Array(terrains)
    board = fresh_board
    specials_of = lambda do |spot|
      neighbors(spot).select { |r, c| terrains.include?(board.terrain_at(r, c)) }
    end

    # Only start from hexes already touching at least one (but not too
    # many) specials - starting from "0 specials" hexes wastes the search
    # wandering through terrain with nothing relevant nearby.
    starts = empty_buildable_hexes.select { |spot| specials_of.call(spot).size.between?(1, count) }
    starts.each do |start|
      counts = Hash.new(0)
      specials_of.call(start).each { |s| counts[s] += 1 }
      chain = grow_chain_for_specials([ start ], counts, specials_of, count, max_length, require_redundant)
      return chain if chain
    end
    nil
  end

  def game_player(order)
    @game.game_players.find_by!(order: order)
  end

  # Canonical, order-normalized game state for round-trip comparison. Mirrors
  # the fields game_replayer_test treats as the replayable state.
  def snapshot
    state = @game.capture_snapshot
    state.merge(
      "board_contents" => state["board_contents"].sort_by { |e| [ e["r"], e["c"] ] },
      "players" => state["players"].sort_by { |p| p["order"] }
    )
  end

  private


  def create_player(order, hand)
    user = User.create!(
      handle: "scenario-#{@game.id}-p#{order}",
      email_address: "scenario-#{@game.id}-p#{order}@example.com",
      password: "password",
      approved: true
    )
    GamePlayer.create!(
      game: @game,
      player: user,
      order: order,
      hand: Array(hand),
      supply: { "settlements" => Game::SETTLEMENTS_PER_PLAYER },
      tiles: []
    )
  end

  # Backtracking search extending `chain`, stopping once it touches exactly
  # `count` distinct specials (pruning branches that would exceed `count`),
  # and - if `require_redundant` - one of those specials is touched by 2+
  # of the chain's hexes. `counts` maps each touched special position to how
  # many chain hexes are adjacent to it.
  def grow_chain_for_specials(chain, counts, specials_of, count, max_length, require_redundant)
    if counts.size == count && (!require_redundant || counts.value?(2))
      return chain
    end
    return nil if chain.size >= max_length

    candidates = neighbors(chain.last).filter_map do |n|
      next if chain.include?(n)
      next unless @game.board_contents.empty?(*n)
      next unless Tiles::Tile::BUILDABLE_TERRAIN.include?(fresh_board.terrain_at(*n))

      new_counts = counts.dup
      specials_of.call(n).each { |s| new_counts[s] += 1 }
      next if new_counts.size > count

      [ n, new_counts ]
    end

    # Try hexes that add a new special, or repeat an existing one, first -
    # this converges toward the goal instead of wandering through terrain.
    candidates.sort_by! { |_, new_counts| -(new_counts.size - counts.size + new_counts.values.count { |v| v == 2 }) }
    candidates.each do |n, new_counts|
      result = grow_chain_for_specials(chain + [ n ], new_counts, specials_of, count, max_length, require_redundant)
      return result if result
    end
    nil
  end

  # Backtracking search extending `chain` by `remaining` more empty,
  # buildable hexes adjacent to its last entry, none in `excluding`.
  def extend_chain(chain, remaining, excluding)
    return chain if remaining.zero?

    neighbors(chain.last).each do |n|
      next if chain.include?(n) || excluding.include?(n)
      next unless @game.board_contents.empty?(*n)
      next unless Tiles::Tile::BUILDABLE_TERRAIN.include?(fresh_board.terrain_at(*n))

      extended = extend_chain(chain + [ n ], remaining - 1, excluding)
      return extended if extended
    end
    nil
  end

  def mutate_board
    @game.board_contents_will_change!
    yield @game.board_contents
    @game.board = nil
    @game.save!
  end

  def perform
    @game.reload
    @game.board = nil
    result = yield TurnEngine.new(@game)
    raise IllegalMove, result if result.is_a?(String)
    @game.reload
    @game.board = nil
    result
  end

  # Memoized via Game#instantiate_board; perform/mutate_board reset @game.board
  # to nil after any state change, so this only rebuilds when stale.
  def fresh_board
    @game.instantiate
  end
end
