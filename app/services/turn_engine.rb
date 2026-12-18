class TurnEngine
  # Exposed so a Sub-phase's #click can reach the game to orchestrate its own
  # action (State pattern: phase = State, engine = Context).
  attr_reader :game

  def initialize(game)
    @game = game
    @emptied = []
  end

  # An engine for rendering one view of the game. It remembers which tiles are usable, which is
  # costly and asked by every panel. Never play moves with it: the answers go stale.
  def self.for_display(game)
    new(game).tap { |engine| engine.instance_variable_set(:@activatable, {}) }
  end

  def click(coordinate)
    action do
      next resolve_plateau(coordinate) if plateau_pending?
      before = @game.board_contents.settlements_for(@game.current_player.order)
      result = @game.turn_phase.click(coordinate, self)
      next result if !result.is_a?(String) && offer_plateau(before) # reactions wait for the choice
      open_reactions!
      result
    end
  end

  # Popup gestures on the player's own meeple (remove it, or pick it up to move).
  def remove_meeple(coordinate) = action { @game.turn_phase.remove_meeple(coordinate, self) }
  def select_meeple(coordinate) = action { @game.turn_phase.select_meeple(coordinate, self) }

  # --- Board mutation ----------------------------------------------------------
  # How a Sub-phase changes the board. Each method logs the move, marks the board changed,
  # updates supply and runs the Aftermath; the Sub-phase only picks the hex and what comes next.

  PLACED = { warrior: "a warrior", ship: "their ship", wagon: "their wagon", city_hall: "their City Hall",
             wall: "a stone wall", scout: "a Scout" }.freeze

  # Places a piece of +kind+ for +by+ on +hexes+ (one hex, or a City Hall's cluster, centre first).
  # A settlement may be an owed Temple +piece+, which is not drawn from supply; +card+ is the terrain
  # card it was built with. Walls and Scouts are not builds, so they have no Aftermath.
  def place_piece(kind, hexes, by:, tile_klass: nil, piece: nil, card: nil)
    row, col = hexes.first
    return build_settlement(by, row, col, card || @game.board_contents.terrain_at(row, col), tile_klass:, piece:) if kind == :settlement
    record_move(action: "place_#{kind}", deliberate: true, reversible: true, game_player: by, to: "[#{row}, #{col}]",
                payload: (tile_klass && { "klass" => tile_klass }),
                message: "#{by.player.handle} placed #{PLACED.fetch(kind)} at [#{row}, #{col}]")
    @game.board_contents_will_change!
    case kind
    when :wall
      @game.board_contents.place_wall(row, col)
      @game.stone_walls -= 1
    when :scout
      @game.board_contents.place_scout(row, col, by.order)
    when :city_hall
      hexes.each { |r, c| @game.board_contents.place_city_hall_hex(r, c, by.order) }
      by.decrement_city_hall_supply!
    else
      @game.board_contents.public_send("place_#{kind}", row, col, by.order)
      by.public_send("decrement_#{kind}_supply!")
    end
    after_piece_placed(by, hexes) unless kind.in?(%i[wall scout])
  end

  REMOVED = { "warrior" => "a warrior", "ship" => "their ship", "wagon" => "their wagon" }.freeze

  # Takes the piece at +at+ off the board, acting as +by+ (who may not be its owner). The piece
  # goes back to its owner's supply, is set aside for Temple (which holds the ending off), or is
  # discarded (Volcano). The owner may lose tiles the piece was next to.
  def remove_piece(at, by:, to: :supply, action: nil, message: nil, payload: nil)
    row, col = at
    piece = @game.board_contents.meeple_at(row, col) # nil: a settlement
    owner = @game.game_players.find { |gp| gp.order == @game.board_contents.player_at(row, col) }
    record_move(action: action || "remove_#{piece}", deliberate: true, reversible: true, game_player: by,
                from: "[#{row}, #{col}]", payload: payload,
                to: (to == :set_aside ? "set_aside" : ("player_#{owner.order}_supply" if to == :supply && owner != by)),
                message: message || "#{by.player.handle} removed #{REMOVED.fetch(piece)} from [#{row}, #{col}]")
    @game.board_contents_will_change!
    @game.board_contents.remove(row, col)
    case to
    when :supply then owner.return_piece_to_supply!(piece)
    when :set_aside then set_aside(owner, piece || "settlement")
    end
    apply_tile_forfeit(owner)
  end

  # --- Plateaus decree -------------------------------------------------------
  # Any build (a settlement, warrior, ship or wagon placed, nothing moved or removed) next to empty
  # mountains pauses for a choice: click a highlighted mountain to move the piece there, or click
  # the piece again to leave it. The pending build's hex is kept in the builder's supply, so undo
  # (which restores the supply) takes back the whole build. The build and the move are separate
  # log entries, each followed by its own tile forfeit/pickup check (all goals but Mayors are decided at the build hex).
  # Any Canoe reactions the build set off (and a Canoe build's own end) wait, remembered in the pending entry, until the choice is made.

  def plateau_pending? = @game.playing? && plateau_from.present?

  def plateau_from = @game.current_player&.supply&.dig("plateau", "from")

  def plateau_options(row, col)
    @game.instantiate
    # Without the piece itself, so a warrior doesn't block the hexes it could move to.
    contents = @game.board_contents.dup.tap { |c| c.remove(row, col) }
    contents.neighbors_where(row, col) { |nr, nc| contents.terrain_at(nr, nc) == "M" && contents.available_for_building?(nr, nc) }
  end

  # Starts the choice if the click was such a build; true when it did.
  def offer_plateau(before)
    return false unless @game.plateaus?
    player = @game.current_player
    after = @game.board_contents.settlements_for(player.order)
    added = after - before
    return false unless added.one? && (before - after).empty? && !@game.board_contents.city_hall_at?(*added.first)
    return false if plateau_options(*added.first).empty?
    player.supply["plateau"] = { "from" => added.first, "reaction_done" => @reaction_done, "emptied" => @emptied.size }
    @reaction_done = false
    @emptied.clear
    player.save
    true
  end

  def resolve_plateau(coordinate)
    player = @game.current_player
    from = plateau_from
    target = [ coordinate.row, coordinate.col ]
    unless target == from
      return "Not available" unless plateau_options(*from).include?(target)
      @game.board_contents_will_change!
      @game.board_contents.move_settlement(*from, *target)
      record_move(
        action: "plateau_move",
        deliberate: false,
        reversible: true,
        game_player: player,
        from: "[#{from[0]}, #{from[1]}]",
        to: "[#{target[0]}, #{target[1]}]",
        message: "#{player.player.handle} moved the settlement from [#{from[0]}, #{from[1]}] to the mountain at [#{target[0]}, #{target[1]}]"
      )
      after_piece_moved(player, *target) # Mayors is the only goal checked again: it counts the build and the move
    end
    pending = player.supply.delete("plateau")
    @reaction_done = pending["reaction_done"]
    emptied = pending["emptied"] == true ? 1 : pending["emptied"].to_i # true: saved before the count was kept
    emptied.times { @emptied << :deferred }
    player.save
    @game.save
    open_reactions!
  end

  def plateau_turn_state
    "#{@game.current_player.player.handle}: move to mountain or click again"
  end

  # --- Canoe reactions -------------------------------------------------------
  # Taking the last tile from a location lets every other player's Canoe tiles react,
  # in turn order starting after the active player (who never reacts to their own
  # emptying). First the mover confirms or undoes (CanoeConfirmPhase); then
  # current_player and phase are swapped to each reactor in turn, and the
  # interrupted state waits on game.interrupts (a stack, since a Canoe build can
  # itself empty a location). Each reactor's time counts against their own clock.
  # The confirmation is only needed when control passes to another player.

  def skip_canoe
    return "Not allowed" unless @game.turn_phase.type == "canoe" && !plateau_pending?
    capture_undo_snapshot
    record_move(
      action: "skip_canoe",
      deliberate: true,
      reversible: true,
      message: "#{@game.current_player.player.handle} declines to build"
    )
    finish_reaction!
    open_reactions!
  end

  def confirm_canoe
    phase = @game.turn_phase
    return "Not allowed" unless phase.type == "canoe_confirm"
    @game.moves.where(deliberate: true).order(order: :desc).first&.update!(reversible: false)
    log_canoe_start(phase.holders)
    @game.interrupts = reaction_frames(phase.resume, phase.holders)
    advance_reactions!
    @game.save
  end

  def finish_reaction!
    @reaction_done = true
  end

  def activate_outpost
    capture_undo_snapshot
    @game.instantiate
    game_player = @game.current_player
    return "No outpost tile" unless game_player.find_unused_tile("OutpostTile")
    return "Not in build action" unless build_action?
    record_move(
      action: "activate_outpost",
      deliberate: true,
      reversible: true,
      game_player: game_player,
      message: "#{game_player.player.handle} activated the Outpost tile"
    )
    game_player.mark_tile_used!("OutpostTile")
    @game.turn_phase = @game.turn_phase.with_outpost_active
    game_player.save
    @game.save
  end

  def activate_fort_tile
    return "Not available" if plateau_pending?
    capture_undo_snapshot
    @game.instantiate
    game_player = @game.current_player
    return "Not available" unless @game.turn_phase.mandatory_build?
    return "Not available" unless game_player.find_unused_tile("FortTile")
    return "No settlements left" unless game_player.settlements_remaining?

    begin_fort(game_player)
  end

  # Fort's action once chosen (directly, or copied by Bazaar): draw a card and build on it.
  def begin_fort(game_player)
    record_move(
      action: "activate_fort",
      deliberate: true,
      reversible: false,
      game_player: game_player,
      message: "#{game_player.player.handle} activated the Fort tile"
    )

    drawn_card = @game.deck.shift
    if @game.deck.empty?
      @game.deck = @game.discard.shuffle
      @game.discard.clear
    end
    @game.discard.push(drawn_card)
    record_move(
      action: "draw_fort_card",
      deliberate: false,
      reversible: false,
      game_player: game_player,
      payload: { "card" => drawn_card },
      message: "#{game_player.player.handle} drew a #{Boards::Board.card_name(drawn_card)} card"
    )

    @game.turn_phase = TurnPhase::FortPhase.new(fort_terrain: drawn_card, chosen_terrain: @game.turn_phase.chosen_terrain)
    @game.save
  end

  # Cathedral's modal: "add" 1 to the count (ends the action) or "build" with it. Both log a
  # deliberate selection plus the choice, so one undo removes them together.
  def activate_cathedral(mode)
    capture_undo_snapshot
    @game.instantiate
    game_player = @game.current_player
    tile = game_player.find_unused_tile("CathedralTile")
    return "Not available" unless tile && tile_activatable?(tile) && %w[add build].include?(mode)
    return "Not available" if mode == "build" && game_player.cathedral_count.zero?

    record_move(
      action: "select_action",
      deliberate: true,
      reversible: true,
      to: "cathedral",
      payload: { "klass" => "CathedralTile" },
      message: "#{game_player.player.handle} selected the cathedral action"
    )
    begin_cathedral(game_player, mode)
    game_player.save
    @game.save
  end

  # Cathedral's action once chosen (directly, or copied by Bazaar).
  def begin_cathedral(game_player, mode)
    handle = game_player.player.handle
    if mode == "add"
      game_player.add_cathedral!
      game_player.mark_tile_used!("CathedralTile")
      record_move(
        action: "cathedral_add",
        deliberate: false,
        reversible: true,
        message: "#{handle} added 1 to their Cathedral count (#{game_player.cathedral_count})"
      )
    else
      record_move(
        action: "cathedral_build",
        deliberate: false,
        reversible: true,
        message: "#{handle} chose to build with the Cathedral (#{game_player.cathedral_count} available)"
      )
      @game.turn_phase = TurnPhase::TileBuildPhase.new(
        action_type: "cathedral",
        klass_name: "CathedralTile",
        chosen_terrain: @game.turn_phase.chosen_terrain,
        remaining: game_player.cathedral_count
      )
    end
  end

  # Bazaar: what it can copy, as {klass:, mode:, label:} entries (Cathedral offers one per
  # choice). Any other location tile you hold that could act now, used or not, except tiles
  # acquired this turn.
  def bazaar_entries(game_player)
    copy_entries(game_player, game_player.tiles || [], prefix: "Copy")
  end

  # The entries for copying the action of any of +tiles+, performed with game_player's own pieces.
  def copy_entries(game_player, tiles, prefix:, fresh_blocks: true)
    @game.instantiate
    tiles.uniq { |t| t["klass"] }.flat_map do |tile|
      tile_obj = Tiles::Tile.for_klass(tile["klass"])&.new(0)
      next [] unless tile_obj&.bazaar_copyable? && !(fresh_blocks && tile["fresh"])
      next [] unless tile_obj.passive_effect? || tile_actionable?(tile)
      name = tile["klass"].delete_suffix("Tile").titleize
      if tile_obj.cathedral_tile?
        entries = [ { klass: tile["klass"], mode: "add", label: "#{prefix} #{name}: Add 1 to Count" } ]
        entries << { klass: tile["klass"], mode: "build", label: "#{prefix} #{name}: Build (#{game_player.cathedral_count} left)" } if game_player.cathedral_count.positive?
        entries
      else
        [ { klass: tile["klass"], mode: nil, label: "#{prefix} #{name}#{" (cannot be undone)" if tile_obj.fort_tile?}" } ]
      end
    end
  end

  # The player who plays just before game_player (their right-hand opponent), skipping resigned players.
  def right_opponent(game_player)
    seated = @game.game_players.sort_by(&:order)
    index = seated.index(game_player)
    (1...seated.size).map { |i| seated[(index - i) % seated.size] }.find { |gp| !gp.resigned? }
  end

  # Spy Network: the opponent to the right's location tiles (held, used or not), plus, if they hold a
  # Bazaar, your own tiles it could copy. Entries add `via: "BazaarTile"` for the latter.
  def spy_entries(game_player)
    opponent = right_opponent(game_player)
    return [] unless opponent
    held = opponent.tiles || []
    direct = copy_entries(game_player, held, prefix: "Spy on", fresh_blocks: false)
    return direct unless held.any? { |t| t["klass"] == "BazaarTile" }
    via_bazaar = copy_entries(game_player, game_player.tiles || [], prefix: "Spy via Bazaar:")
      .reject { |e| direct.any? { |d| d[:klass] == e[:klass] && d[:mode] == e[:mode] } }
      .map { |e| e.merge(via: "BazaarTile") }
    direct + via_bazaar
  end

  # Spy Network acts like the tile it uses, as Bazaar does, but uses up the Spy Network tile.
  def activate_spy(target_klass, mode = nil, via = nil)
    capture_undo_snapshot
    @game.instantiate
    game_player = @game.current_player
    spy = game_player.find_unused_tile("SpyNetworkTile")
    return "Not available" unless spy && tile_activatable?(spy)
    return "Not available" unless spy_entries(game_player).any? { |e| e[:klass] == target_klass && e[:mode] == mode && e[:via] == via }

    handle = game_player.player.handle
    name = target_klass.delete_suffix("Tile").titleize
    record_move(
      action: "select_action",
      deliberate: true,
      reversible: true,
      to: "spynetwork",
      payload: { "klass" => "SpyNetworkTile" },
      message: "#{handle} selected the spy network action"
    )
    record_move(
      action: "spy_copy",
      deliberate: false,
      reversible: true,
      payload: { "klass" => target_klass, "mode" => mode, "via" => via },
      message: "#{handle} chose to use the #{name} action with Spy Network"
    )
    game_player.supply["bazaar_copy"] = target_klass
    game_player.supply["copy_via"] = "SpyNetworkTile"
    begin_copied_action(game_player, target_klass, mode)
    game_player.clear_copy! if @game.turn_phase.mandatory_build? # nothing left to do
    game_player.save
    @game.save
  end

  # Bazaar acts like the tile it copies: its name stands for the Bazaar tile while that action
  # runs (GamePlayer#find_unused_tile / mark_tile_used!). Logged as a deliberate selection plus
  # the choice, so one undo removes both.
  def activate_bazaar(target_klass, mode = nil)
    capture_undo_snapshot
    @game.instantiate
    game_player = @game.current_player
    bazaar = game_player.find_unused_tile("BazaarTile")
    return "Not available" unless bazaar && tile_activatable?(bazaar)
    return "Not available" unless bazaar_entries(game_player).any? { |e| e[:klass] == target_klass && e[:mode] == mode }

    handle = game_player.player.handle
    name = target_klass.delete_suffix("Tile").titleize
    record_move(
      action: "select_action",
      deliberate: true,
      reversible: true,
      to: "bazaar",
      payload: { "klass" => "BazaarTile" },
      message: "#{handle} selected the bazaar action"
    )
    record_move(
      action: "bazaar_copy",
      deliberate: false,
      reversible: true,
      payload: { "klass" => target_klass, "mode" => mode },
      message: "#{handle} chose to copy the #{name} action with Bazaar"
    )
    game_player.supply["bazaar_copy"] = target_klass
    begin_copied_action(game_player, target_klass, mode)
    game_player.clear_copy! if @game.turn_phase.mandatory_build? # nothing left to do
    game_player.save
    @game.save
  end

  def select_action(type)
    return "Not available" if plateau_pending?
    klass_name = tile_klass_name_for_type(type)
    return "Not available" unless tile_phase_open?
    capture_undo_snapshot
    payload = { "klass" => klass_name }
    tile_klass = Tiles::Tile.for_klass(klass_name)
    tile_obj = tile_klass&.new(0)
    selected_phase = build_selected_phase(type, klass_name, tile_obj, payload)
    return selected_phase if selected_phase.is_a?(String)
    record_move(
      action: "select_action",
      deliberate: true,
      reversible: true,
      to: type,
      payload: payload,
      message: "#{@game.current_player.player.handle} selected the #{type} action"
    )
    phase_result = @game.turn_phase.transition(
      TurnPhase::Events::TileActionSelected.new,
      TurnPhase::Facts::TileActionSelection.new(selected_phase: selected_phase)
    )
    @game.turn_phase = phase_result.next_phase
    @game.save
  end

  # The phase a tile's action runs in, or an error string. Shared by selecting a tile and by
  # Bazaar copying one.
  def build_selected_phase(type, klass_name, tile_obj, payload)
    if tile_obj&.builds_settlement? || tile_obj&.places_wall?
      TurnPhase::TileBuildPhase.new(
        action_type: type,
        klass_name: klass_name,
        chosen_terrain: @game.turn_phase.chosen_terrain,
        remaining: (tile_obj.build_quota if tile_obj.repeats_build?),
        walls_placed: (0 if tile_obj.places_wall?)
      )
    elsif tile_obj&.moves_settlement? && !tile_obj.resettles?
      TurnPhase::SettlementMovePhase.new(
        action_type: type,
        klass_name: klass_name,
        chosen_terrain: @game.turn_phase.chosen_terrain
      )
    elsif tile_obj&.resettles?
      TurnPhase::ResettlementPhase.new(
        budget: 4,
        moves: 0
      )
    elsif tile_obj&.places_meeple? && %w[ship wagon].include?(tile_obj.meeple_kind)
      TurnPhase::MeepleMovementPhase.new(
        action_type: type,
        klass_name: klass_name,
        budget: 3,
        moves: 0
      )
    elsif tile_obj&.places_meeple? && tile_obj.meeple_kind == "warrior"
      TurnPhase::MeepleActionPhase.new(
        action_type: type,
        klass_name: klass_name
      )
    elsif tile_obj&.places_city_hall?
      TurnPhase::CityHallPhase.new(
        action_type: type,
        klass_name: klass_name
      )
    elsif tile_obj&.sets_aside_settlement?
      TurnPhase::SetAsidePhase.new(action_type: type, klass_name: klass_name)
    elsif tile_obj&.places_scouts?
      TurnPhase::ScoutPhase.new(
        remaining: Tiles::Location::ScoutCabinTile::SCOUTS - @game.board_contents.scouts_for(@game.current_player.order).size,
        chosen_terrain: @game.turn_phase.chosen_terrain
      )
    elsif tile_obj&.sword_tile?
      opponents = @game.game_players
        .reject { |gp| gp == @game.current_player }
        .select { |gp| @game.board_contents.settlements_for(gp.order).any? }
        .map(&:order)
        .sort
      return "No opponents with settlements" if opponents.empty?
      payload["pending_orders"] = opponents
      TurnPhase::TargetedRemovalPhase.new(
        action_type: type,
        klass_name: klass_name,
        pending_orders: opponents
      )
    else
      raise ArgumentError, "no TurnPhase for action type #{type.inspect}"
    end
  end

  def end_tile_action
    return "Not available" if plateau_pending?
    @game.instantiate
    game_player = @game.current_player
    return end_silo_choice(game_player) if @game.turn_phase.type == "silo"
    tile_klass_name = current_action_tile_klass
    return end_cancellable_action(game_player, tile_klass_name) if Tiles::Tile.for_klass(tile_klass_name)&.new(0)&.cancellable_action?
    current_phase = @game.turn_phase
    moves_made = current_phase.moves.to_i
    walls_placed = current_phase.walls_placed.to_i
    return "Not allowed" unless moves_made >= 1 || walls_placed >= 1

    game_player.mark_tile_used!(tile_klass_name)
    reset_to_mandatory
    game_player.save
    @game.save
  end

  # Before the first build, ending the action cancels the selection (as an undo would). After
  # building, it is a move of its own, so it can be undone separately from the builds.
  def end_cancellable_action(game_player, klass_name)
    last = @game.moves.where(deliberate: true).order(:id).last
    return undo_last_move if last&.action == "select_action"

    capture_undo_snapshot
    record_move(
      action: "end_tile_action",
      deliberate: true,
      reversible: true,
      message: "#{game_player.player.handle} ended the #{klass_name.delete_suffix("Tile").titleize} action"
    )
    game_player.mark_tile_used!(klass_name)
    reset_to_mandatory
    game_player.save
    @game.save
  end

  def tile_activatable?(tile)
    return false if tile["used"]
    return tile_actionable?(tile) unless @activatable
    @activatable.fetch(tile) { @activatable[tile] = tile_actionable?(tile) }
  end

  # Everything about a tile being usable this turn except whether it is already used, which
  # Bazaar ignores when copying.
  # Tiles are only usable before the first mandatory build, or once none can be built.
  def tile_phase_open?
    @game.turn_phase.mandatory_build? &&
      (@game.mandatory_untouched?(@game.current_player) || !@game.can_build_mandatory?(@game.current_player))
  end

  def tile_actionable?(tile)
    return false if plateau_pending?
    return false unless Tiles::Tile.for_klass(tile["klass"])
    return false unless tile_phase_open?
    @game.instantiate
    tile_obj = Tiles::Tile.from_hash(tile).with_player(@game.current_player)
    return bazaar_entries(@game.current_player).any? if tile_obj.bazaar_tile?
    return spy_entries(@game.current_player).any? if tile_obj.spy_network_tile?
    return false if tile_obj.places_wall? && @game.stone_walls <= 0
    return false if tile_obj.builds_settlement? && !@game.current_player.settlements_remaining?
    player = @game.current_player
    # Until a terrain is locked, a tile is usable if any terrain in hand (dual card, Crossroads pair) has a target.
    terrains = (ct = effective_terrain(player)) ? [ ct ] : player.hand_terrains.presence || [ nil ]
    ctx = { player_order: player.order, board_contents: @game.board_contents, supply: player.supply_hash }
    terrains.any? { |terrain| tile_obj.activatable?(**ctx, hand: terrain) }
  end

  def turn_endable?
    return false if plateau_pending?
    return true if @game.playing? && %w[silo volcano].include?(@game.turn_phase.type) && @game.turn_phase.action_spent?
    @game.playing? &&
      @game.turn_phase.mandatory_build? &&
      !@game.can_build_mandatory?(@game.current_player)
  end

  # Tiles the current player would waste by ending the turn now. Outpost is only usable
  # during a build, so it counts while there is something to undo.
  def unspent_tile_count
    return 0 unless @game.turn_phase.mandatory_build?
    (@game.current_player.tiles || []).count do |tile|
      tile["klass"] == "OutpostTile" ? !tile["used"] && undo_allowed? : tile_activatable?(tile)
    end
  end

  def outpost_activatable?(tile)
    return false if tile["used"] || plateau_pending?
    return false unless build_action?
    return false if @game.turn_phase.outpost_active?
    @game.current_player.settlements_remaining?
  end

  # Canoe reactions and their confirmation gate are not the holder's own turn.
  def canoe_interrupt?
    canoe_reaction? || canoe_confirmation?
  end

  def silo_prompt?
    @game.playing? && @game.turn_phase.type == "silo" && @game.turn_phase.mode.nil?
  end

  def silo_turn_state(phase)
    handle = @game.current_player.player.handle
    prefix = "For Silo #{phase.silo} (of #{phase.of}): #{handle}"
    if phase.mode.nil?
      "#{prefix} must choose to build or move, or skip"
    elsif phase.action_spent?
      "#{prefix} must end the turn"
    elsif phase.mode == "build"
      "#{prefix} may build (#{phase.remaining} left)"
    else
      "#{prefix} may move a piece (#{phase.remaining} left)"
    end
  end

  def volcano_turn_state(phase)
    handle = @game.current_player.player.handle
    return "Volcano: #{handle} must end the turn" if phase.action_spent?
    "Volcano: #{handle} must remove #{phase.remaining} more #{phase.remaining == 1 ? 'piece' : 'pieces'}"
  end

  def tile_action_endable?
    @game.playing? && @game.turn_phase.tile_action_endable?
  end

  def tile_used?(tile)
    tile["used"] || (tile["klass"] == "MandatoryTile" && turn_endable?)
  end

  def undo_allowed?
    last_move = @game.moves.where(deliberate: true).order(order: :desc).first
    return false unless last_move
    last_move.reversible && (last_move.game_player_id.nil? || last_move.game_player_id == @game.current_player_id)
  end

  def canoe_reaction?
    @game.playing? && @game.turn_phase.type == "canoe"
  end

  def canoe_confirmation?
    @game.playing? && @game.turn_phase.type == "canoe_confirm"
  end

  def turn_state
    return "Game over" unless @game.current_player_id
    return plateau_turn_state if plateau_pending?
    current_phase = @game.turn_phase
    case current_phase.type
    when "canoe_confirm"
      return "#{@game.current_player.player.handle} (Canoe Reaction): confirm or undo"
    when "canoe"
      return "#{@game.current_player.player.handle} may build on Water or Swamp (Canoe), or skip"
    when "silo"
      return silo_turn_state(current_phase)
    when "volcano"
      return volcano_turn_state(current_phase)
    end
    action_type = current_phase.type
    tile_klass = Tiles::Tile.for_klass(current_action_tile_klass) if action_type != "mandatory"
    if tile_klass
      tile_for_msg = tile_klass.new(0)
      hand_for_msg = if tile_for_msg.fort_tile?
        current_phase.fort_terrain
      else
        player = @game.current_player
        (ct = effective_terrain(player)) ? [ ct ] : player.hand_terrains
      end
      msg = tile_for_msg.action_message(
        player_handle: @game.current_player.player.handle,
        terrain_names: Boards::Board::TERRAIN_NAMES,
        hand: hand_for_msg
      )
      remaining = current_phase.remaining
      remaining ? "#{msg} (#{remaining} remaining)" : msg
    else
      has_activatable = (@game.current_player&.tiles || []).any? { |t| tile_activatable?(t) }
      if @game.can_build_mandatory?(@game.current_player)
        player = @game.current_player
        names = Boards::Board::TERRAIN_NAMES
        terrains = (ct = effective_terrain(player)) ? [ ct ] : player.hand_terrains
        # Unchosen dual card: mandatory_count is the full count; Swamp builds one fewer.
        swamp, others = terrains.partition { |t| terrains.size > 1 && t == "B" }
        helpers = ActionController::Base.helpers
        options = []
        options << "#{helpers.pluralize(@game.mandatory_count, "settlement")} on #{others.map { |t| names[t] }.join(" or ")}" if others.any?
        options << "#{helpers.pluralize(@game.mandatory_count - 1, "settlement")} on #{names["B"]}" if swamp.any?
        from_temple = [ player.owed_temple_pieces.size, @game.mandatory_count ].min
        options[-1] += " (#{from_temple} from Temple)" if from_temple.positive?
        options << "select a tile" if has_activatable
        "#{player.player.handle} must build #{options.to_sentence(two_words_connector: " or ", last_word_connector: ", or ")}"
      else
        "#{@game.current_player.player.handle} must end their turn" \
        "#{" or select a tile" if has_activatable}"
      end
    end
  end

  # Scouts last only for the turn they were placed.
  def remove_scouts(game_player)
    return if @game.board_contents.scouts_for(game_player.order).empty?
    @game.board_contents_will_change!
    @game.board_contents.remove_scouts(game_player.order)
    record_move(
      action: "remove_scouts",
      deliberate: false,
      reversible: false,
      game_player: game_player,
      message: "#{game_player.player.handle}'s Scouts were removed"
    )
  end

  def end_turn
    return "Not available" if plateau_pending?
    return end_silo_turn(@game.current_player) if @game.turn_phase.type == "silo"
    return end_volcano_turn(@game.current_player) if @game.turn_phase.type == "volcano"
    capture_undo_snapshot
    Rails.logger.debug("END TURN REQUESTED on GAME #{@game.id}")
    Rails.logger.debug(" - current player #{@game.current_player.inspect}")
    @game.instantiate
    game_player = @game.current_player
    apply_clock!(game_player) if @game.timed?
    card_discarded = game_player.hand
    @game.discard.push(*game_player.hand)
    new_cards = [ @game.next_card ]
    new_cards << @game.next_card if has_crossroads_tile?(game_player)
    game_player.extra_cards.times { new_cards << @game.next_card }
    game_player.supply.delete("extra_cards")
    game_player.clear_copy!
    game_player.supply.delete("rovers")
    game_player.hand = new_cards
    card_drawn = game_player.hand
    reshuffled = @game.discard.empty?
    game_player.end_temple_turn!
    remove_scouts(game_player)
    @game.current_action = { "type" => "mandatory" }
    @game.turn_started_at = Time.current if @game.timed?
    next_order = (@game.current_player.order + 1) % @game.game_players.count
    Rails.logger.debug(" - next in order #{next_order}")
    @game.current_player = @game.game_players.find { |p| p.order == next_order }
    Rails.logger.debug(" - next player #{@game.current_player.inspect}")
    @game.current_player.reset_tiles!
    @game.current_player.start_temple_turn!
    @game.mandatory_count = Game::MANDATORY_COUNT + @game.current_player.temple_due
    @game.clamp_mandatory_to_supply!(@game.current_player)
    @game.current_player.supply["mandatory_start"] = @game.mandatory_count
    # Forfeit expired nomad tiles
    game_player.tiles = (game_player.tiles || []).reject do |tile|
      tile["expires_on_turn"] && tile["expires_on_turn"] == @game.turn_number
    end
    # Increment turn number
    @game.turn_number += 1
    record_move(
      action: "end_turn",
      deliberate: true,
      reversible: false,
      game_player: game_player,
      payload: { "card_discarded" => card_discarded, "card_drawn" => card_drawn,
                 "reshuffled" => reshuffled },
      message: "#{game_player.player.handle} ended their turn"
    )
    log_turn_start(@game.current_player)
    max_order = @game.game_players.count - 1
    wrap_up = lambda do
      ActiveRecord::Base.transaction do
        game_player.save
        @game.current_player.save
        @game.save
      end
      @game.score_history if game_player.order == max_order # store this round's scores now
      if @game.ending? && game_player.order == max_order
        begin_silo_round(game_player) || begin_volcano_round(game_player) || finish_game(game_player)
      end
    end
    # On the final round the turn passes on paper before the game ends or an end-of-game round
    # moves it again, so wait to see where it lands before telling anyone.
    @game.ending? && game_player.order == max_order ? @game.announce_turn_afterwards(&wrap_up) : wrap_up.call
  end

  # Owed Temple pieces of different types may be built in either order: the types on offer.
  def temple_piece_choices
    return [] unless @game.playing? && @game.turn_phase.mandatory_build?
    @game.current_player.temple_piece_choices(@game.mandatory_count)
  end

  def choose_temple_piece(piece)
    choices = temple_piece_choices
    return "Not available" unless choices.size > 1 && choices.include?(piece)
    capture_undo_snapshot
    @game.instantiate
    game_player = @game.current_player
    record_move(action: "choose_temple_piece", deliberate: true, reversible: true, payload: { "piece" => piece },
                message: "#{game_player.player.handle} will build a #{piece} from Temple next")
    game_player.supply["temple_pick"] = piece
    game_player.save
    @game.save
    nil
  end

  # The Silo prompt's answer: "build" or "move" opens that mode, "skip" gives up this Silo.
  def silo_choice(mode)
    phase = @game.turn_phase
    return "Not available" unless phase.type == "silo" && phase.mode.nil? && %w[build move skip].include?(mode)
    capture_undo_snapshot
    @game.instantiate
    game_player = @game.current_player
    handle = game_player.player.handle
    label = "Silo #{phase.silo} (of #{phase.of})"
    if mode == "skip"
      record_move(action: "silo_skip", deliberate: true, reversible: true,
                  message: "#{handle} skipped #{label}")
      finish_silo(phase.with_mode("skip"))
    else
      record_move(action: "silo_choose", deliberate: true, reversible: true, payload: { "mode" => mode },
                  message: "#{handle} chose to #{mode} for #{label}")
      @game.turn_phase = phase.with_mode(mode)
      @game.save
    end
  end

  # End action: stops this Silo's build or move early.
  def end_silo_choice(game_player)
    return "Not allowed" unless @game.turn_phase.tile_action_endable?
    capture_undo_snapshot
    record_move(action: "silo_end", deliberate: true, reversible: true,
                message: "#{game_player.player.handle} ended the Silo #{@game.turn_phase.mode}")
    finish_silo(@game.turn_phase)
  end

  # End turn: hands the Silo round on once the player's last Silo is spent.
  def end_silo_turn(game_player)
    return "Not allowed" unless @game.turn_phase.action_spent?
    capture_undo_snapshot
    record_move(action: "silo_end_turn", deliberate: true, reversible: true,
                message: "#{game_player.player.handle} ended their Silo turn")
    advance_silo
  end

  # The next Silo starts at once; after the last one the player stays on, so the choice can
  # still be undone, until they end the turn.
  def finish_silo(phase)
    return advance_silo if phase.silo < phase.of
    @game.turn_phase = phase.with_remaining(0)
    @game.save
  end

  # Next Silo for this player, else the next player's first Silo, else the game ends.
  def advance_silo
    phase = @game.turn_phase
    current = @game.current_player
    if phase.silo < phase.of
      @game.turn_phase = TurnPhase::SiloPhase.new(silo: phase.silo + 1, of: phase.of)
      return @game.save
    end

    nxt = @game.game_players.in_player_order.find do |gp|
      gp.order > current.order && !gp.resigned? && gp.supply["silos"].to_i.positive?
    end
    return (begin_volcano_round(current, pass_clock: true) || finish_game(current)) unless nxt

    pass_clock(current)
    @game.current_player = nxt
    @game.turn_phase = TurnPhase::SiloPhase.new(silo: 1, of: nxt.supply["silos"])
    @game.save
  end

  # Closes the clock of an end-of-game player handing the round on (no increment).
  def pass_clock(from)
    return unless @game.timed?
    apply_clock!(from, credit: false)
    from.save
    @game.turn_started_at = Time.current
  end

  # After the Silo round, the Volcano decree has each player remove a third of their pieces from
  # the volcano's section, in turn order. Counted now so removing pieces doesn't change the others.
  def begin_volcano_round(game_player, pass_clock: false)
    return false unless @game.volcano?
    @game.instantiate
    players = @game.game_players.in_player_order.reject(&:resigned?)
    players.each { |gp| gp.update!(supply: gp.supply.merge("volcano" => @game.volcano_due_for(gp.order))) }
    first = players.find { |gp| gp.supply["volcano"].positive? }
    return false unless first

    pass_clock(game_player) if pass_clock
    record_move(
      action: "begin_volcano_round",
      deliberate: false,
      reversible: false,
      game_player: nil,
      message: "Volcano"
    )
    @game.current_player = first
    @game.turn_phase = TurnPhase::VolcanoPhase.new(remaining: first.supply["volcano"])
    @game.save
    true
  end

  # End turn: next player in order with pieces to remove, else the game ends.
  def end_volcano_turn(game_player)
    return "Not allowed" unless @game.turn_phase.action_spent?
    capture_undo_snapshot
    record_move(action: "volcano_end_turn", deliberate: true, reversible: true,
                message: "#{game_player.player.handle} ended their Volcano turn")
    nxt = @game.game_players.in_player_order.find do |gp|
      gp.order > game_player.order && !gp.resigned? && gp.supply["volcano"].to_i.positive?
    end
    return finish_game(game_player) unless nxt

    pass_clock(game_player)
    @game.current_player = nxt
    @game.turn_phase = TurnPhase::VolcanoPhase.new(remaining: nxt.supply["volcano"])
    @game.save
  end

  def finish_game(game_player)
    record_move(
      action: "end_game",
      deliberate: false,
      reversible: false,
      game_player: nil,
      message: "Game over!"
    )
    @game.save
    @game.complete!
  end

  # After the final regular round, each player with Silos takes one choice per Silo, in turn
  # order. Silos are counted now, so moving away during the round does not change them.
  def begin_silo_round(game_player)
    @game.instantiate
    players = @game.game_players.in_player_order.reject(&:resigned?)
    players.each { |gp| gp.update!(supply: gp.supply.merge("silos" => @game.silos_for(gp.order))) }
    first = players.find { |gp| gp.supply["silos"].positive? }
    return false unless first

    record_move(
      action: "begin_silo_round",
      deliberate: false,
      reversible: false,
      game_player: nil,
      message: "Silo round"
    )
    @game.current_player = first
    @game.turn_phase = TurnPhase::SiloPhase.new(silo: 1, of: first.supply["silos"])
    @game.save
    true
  end

  # The cells the current player may legally target right now, owned by the
  # active sub-phase (State pattern). Recomputed each call (no memo): a derived
  # view of mutable game state that the guards read mid-action, so caching
  # across a mutation would be unsafe.
  def buildable_cells
    return [] unless @game.playing?
    @game.instantiate
    return [ plateau_from ] + plateau_options(*plateau_from) if plateau_pending?
    @game.turn_phase.legal_targets(
      board_contents: @game.board_contents, player: @game.current_player, game: @game
    )
  end

  # Canonical set of hexes the current player may legally click right now, for
  # O(1) membership. This is the single source of truth that both the view
  # (via buildable_cells) and every action guard share, so they cannot drift.
  # It does not include popup-trigger affordances (clicking your own ship/wagon
  # to open the move/remove popup) — those are routed by select_meeple /
  # remove_meeple, not build/move targets.
  def legal_targets
    buildable_cells.to_set
  end

  def city_hall_clusters
    return {} unless @game.turn_phase.city_hall?
    @game.instantiate
    player = @game.current_player
    tile_obj = Tiles::Location::CityHallTile.new(0)
    centers = tile_obj.valid_destinations(
      board_contents: @game.board_contents,
      player_order: player.order, supply: player.supply_hash
    )
    centers.to_h do |r, c|
      cluster = tile_obj.cluster_hexes(r, c, @game.board_contents)
      [ "#{r},#{c}", cluster ]
    end
  end

  def undo_last_move
    last = @game.moves.where(deliberate: true).order(:id).last
    return unless last&.reversible?
    @game.restore_snapshot!(last.snapshot_before)
    @game.moves.where("id >= ?", last.id).destroy_all
  end

  def undo_max
    undo_last_move while undo_allowed?
  end

  private

  # The frame of every board gesture: the undo snapshot, the board loaded, one object per player,
  # and then either everything saved in one transaction, or, if the gesture was refused (a String
  # result), nothing at all.
  def action
    result = nil
    ActiveRecord::Base.transaction(requires_new: true) do
      capture_undo_snapshot
      @game.instantiate
      @game.link_current_player!
      result = yield
      raise ActiveRecord::Rollback if result.is_a?(String)
      @game.game_players.each { |gp| gp.save! if gp.changed? }
      @game.save!
    end
    result.is_a?(String) ? result : true
  end

  # Snapshot of pre-action game state, attached to the deliberate Move an action
  # records so undo can restore it (ADR-0002). Captured at the start of each
  # public action, so it reflects the state immediately before the action even
  # if the engine was constructed earlier. Resetting game_players avoids
  # leaving a stale association cache (current_player and game_players are
  # distinct instances; downstream paths re-read the collection).
  def capture_undo_snapshot
    @snapshot_before = @game.capture_snapshot
    @game.game_players.reset
  end

  # Fischer-with-cap clock accounting for the mover at end_turn: deduct time
  # elapsed since their clock started running, credit the speed's increment,
  # and cap at the bank (a negative result is allowed — the player keeps
  # playing until an opponent claims victory). No deduction at all if the
  # mover hasn't made a deliberate move yet this game (clock_started_at nil);
  # the window otherwise starts at whichever is later, the turn's start or
  # the mover's clock_started_at (it can fall mid-turn on their first move).
  def apply_clock!(game_player, credit: true)
    bank_ms = Game::SPEEDS.fetch(@game.speed)[:bank_ms]
    increment_ms = credit ? Game::SPEEDS.fetch(@game.speed)[:increment_ms] : 0
    elapsed_ms =
      if game_player.clock_started_at.nil?
        0
      else
        window_start = [ @game.turn_started_at, game_player.clock_started_at ].compact.max
        ((Time.current - window_start) * 1000).to_i
      end
    remaining = game_player.time_remaining_ms.to_i - elapsed_ms + increment_ms
    game_player.time_remaining_ms = [ remaining, bank_ms ].min
  end

  # Single seam for recording moves. Increments move_count, defaults the
  # game_player to the current player, and attaches the request's pre-click
  # snapshot to deliberate moves so undo can restore it (ADR-0002). Also the
  # single place a timed player's clock_started_at gets stamped, on their
  # first deliberate move of the game: free thinking time before that.
  def log_turn_start(game_player)
    record_move(action: "turn_start", deliberate: false, reversible: false, game_player: nil, # system entry
                payload: { "hand" => game_player.hand }, message: game_player.reveal_message)
  end

  def record_move(action:, deliberate:, reversible:, message: nil, game_player: :current, from: nil, to: nil, payload: nil)
    mover = game_player == :current ? @game.current_player : game_player
    if deliberate && @game.timed? && mover&.clock_started_at.nil?
      mover.update!(clock_started_at: Time.current)
    end
    @game.move_count += 1
    @game.moves.create!(
      order: @game.move_count,
      game_player: mover,
      action: action,
      deliberate: deliberate,
      reversible: reversible,
      message: message,
      from: from,
      to: to,
      payload: payload,
      snapshot_before: (deliberate ? @snapshot_before : nil)
    )
  end

  # Outpost can be used only on your own turn (never during a Canoe reaction), for the
  # mandatory action or a tile that builds on a named terrain.
  def build_action?
    return false if canoe_interrupt?
    return true if @game.turn_phase.mandatory_build?
    klass = Tiles::Tile.for_klass(current_action_tile_klass)
    klass&.new(0)&.outpost_applies? || false
  end


  # Returns the tile klass name (without "Tiles::" prefix) for the current action.
  def current_action_tile_klass
    @game.turn_phase.tile_klass_name
  end

  # Derives the tile klass name from the action type string.
  # The type is generated by the view as tile["klass"].delete_suffix("Tile").downcase,
  # so we reverse by finding the matching tile in the player's tile list.
  def tile_klass_name_for_type(type)
    tile = @game.current_player.tiles&.find { |t| t["klass"].delete_suffix("Tile").downcase == type }
    tile&.dig("klass") || "#{type.capitalize}Tile"
  end

  def build_settlement(game_player, row, col, terrain, tile_klass: nil, piece: nil)
    owed = piece.present? # a set-aside Temple piece is not drawn from the settlement supply
    payload = { "card" => terrain }
    payload["tile_klass"] = tile_klass if tile_klass
    unless owed
      game_player.decrement_supply!
    end
    game_player.temple_piece_built!(piece) if owed
    still_owed = game_player.owed_temple_pieces
    payload["triggered_ending"] = true if trigger_ending_if_supply_empty(game_player, still_owed)
    record_move(
      action: "build",
      deliberate: true,
      reversible: true,
      game_player: game_player,
      from: "supply",
      to: "[#{row}, #{col}]",
      payload: payload,
      message: "#{game_player.player.handle} built a #{owed ? piece : "settlement"} on #{Boards::Board::TERRAIN_NAMES[terrain]} at [#{row}, #{col}]"
    )
    @game.board_contents_will_change!
    @game.board_contents.restore_piece(piece, row, col, game_player.order)
    after_piece_placed(game_player, [ [ row, col ] ], terrain)
  end

  # The Aftermath of a build (settlement, warrior, wagon, ship, City Hall): goals decided at each
  # hex, Mayors once per row, then tile pickup.
  def after_piece_placed(game_player, hexes, terrain = nil)
    hexes.each do |row, col|
      check_ambassadors_goal(game_player, row, col)
      check_shepherds_goal(game_player, row, col, terrain || @game.board_contents.terrain_at(row, col))
      check_rovers_goal(game_player, row, col)
    end
    hexes.map(&:first).uniq.each { |row| check_mayors_goal(game_player, row) }
    hexes.each { |row, col| apply_tile_pickup(game_player, row, col) }
  end

  # An empty supply with nothing set aside means this player triggered the ending; a set-aside
  # settlement withdraws that trigger until it is built.
  def set_aside(game_player, piece)
    if piece == "settlement" && game_player.settlements_remaining.zero? && game_player.set_aside_settlements_count.zero? && @game.end_trigger_count.positive?
      @game.end_trigger_count -= 1
    end
    game_player.set_aside_settlement!(piece)
  end

  # A settlement set aside by Temple holds the ending off until it is built.
  def trigger_ending_if_supply_empty(game_player, still_owed = [])
    return false unless game_player.settlements_remaining == 0 && game_player.set_aside_settlements_count.zero? &&
      still_owed.exclude?("settlement")
    @game.end_trigger_count += 1
    true
  end

  # Called after every board click: if it emptied a location Canoes can react to, or was a
  # Canoe build, the reactions run, gated by a confirmation if another player is next.
  def open_reactions!
    reacting = @reaction_done
    @reaction_done = false
    holders = canoe_holders * @emptied.size # a full round of reactions for each location emptied
    @emptied.clear
    return unless holders.any? || reacting

    resume = reacting ? { "type" => "reaction_done" } : @game.current_action
    frames = reaction_frames(resume, holders)
    if next_reaction(frames)[1] == @game.current_player.order
      log_canoe_start(holders)
      @game.interrupts = frames
      advance_reactions!
    else
      @game.turn_phase = TurnPhase::CanoeConfirmPhase.new(resume: resume, holders: holders, reacting: reacting)
    end
    @game.save
  end

  # The interrupt stack with a frame for these holders pushed (none when there are none,
  # e.g. after a Canoe build that emptied nothing).
  def reaction_frames(resume, holders)
    return @game.interrupts if holders.empty?
    frame = { "return_order" => @game.current_player.order, "return_action" => resume, "queue" => holders }
    @game.interrupts + [ frame ]
  end

  # Reactor orders, one per Canoe reaction, starting after the current player; the mover is excluded.
  def canoe_holders
    count = @game.game_players.count
    start = @game.current_player.order
    (1...count).flat_map do |i|
      order = (start + i) % count
      [ order ] * canoe_reactions(reactor(order))
    end
  end

  # One reaction per Canoe tile, if the player can build anywhere on Water or Swamp.
  def canoe_reactions(game_player)
    return 0 unless game_player.settlements_remaining?
    @game.instantiate
    return 0 if @game.board_contents.available_cells_of(Tiles::Location::CanoeTile::TERRAINS).empty?
    (game_player.tiles || []).count { |t| t["klass"] == "CanoeTile" }
  end

  # Resolves +frames+ to the next player in control without changing the game: returns
  # [frames, order, action], where action is nil when that player is a Canoe reactor and
  # otherwise the interrupted action to resume. Order is nil when there are no frames.
  def next_reaction(frames)
    frames = frames.deep_dup
    loop do
      frame = frames.last
      return [ frames, nil, nil ] unless frame
      frame["queue"].shift until frame["queue"].empty? || canoe_reactions(reactor(frame["queue"].first)).positive?
      return [ frames, frame["queue"].shift, nil ] if frame["queue"].any?
      frames.pop
      return [ frames, frame["return_order"], frame["return_action"] ] unless frame["return_action"]["type"] == "reaction_done"
    end
  end

  # Moves on to the next reactor, or back to whoever was interrupted.
  def advance_reactions!
    frames, order, action = next_reaction(@game.interrupts)
    return unless order
    @game.interrupts = frames
    hand_over_to(reactor(order))
    if action
      log_canoe("Canoe reactions end")
      @game.current_action = action
    else
      @game.turn_phase = TurnPhase::CanoePhase.new
    end
  end

  def log_canoe(message)
    record_move(action: "canoe_log", deliberate: false, reversible: false, message: message, game_player: nil)
  end

  # Logs the start of Canoe reactions and each player who will not react, and why.
  def log_canoe_start(holders)
    return if holders.empty?
    log_canoe("Canoe reactions begin")
    @game.game_players.sort_by(&:order).each do |gp|
      next if holders.include?(gp.order)
      handle = gp.player.handle
      has_tile = (gp.tiles || []).any? { |t| t["klass"] == "CanoeTile" }
      log_canoe(has_tile ? "#{handle} cannot build with the Canoe" : "#{handle} has no Canoe tile")
    end
  end

  # Swaps the current player; in timed games the outgoing player's elapsed time is charged
  # to their own clock, and the incoming player's clock starts now.
  def hand_over_to(next_player)
    outgoing = @game.current_player
    return if outgoing == next_player
    if @game.timed?
      apply_clock!(outgoing, credit: false)
      outgoing.save!
      @game.turn_started_at = Time.current
    end
    @game.current_player = next_player
  end

  def reactor(order) = @game.game_players.find { |g| g.order == order }

  def apply_tile_forfeit(game_player)
    return if (game_player.tiles || []).empty?
    active_tile_klass = @game.turn_phase.type == "mandatory" ? nil : current_action_tile_klass
    changes = prefer_used_forfeit!(game_player, active_tile_klass)
    record_used_redistribution(game_player, changes) if changes.any?
    game_player.tiles = game_player.tiles.reject do |tile|
      next false unless forfeit_eligible?(tile, active_tile_klass)
      loc = tile["from"]
      should_forfeit = !source_adjacent?(game_player, loc)
      klass = @game.board_contents.tile_klass(*Coordinate.from_key(loc)) || tile["klass"]
      record_forfeit(game_player, klass, loc, tile["used"]) if should_forfeit
      should_forfeit
    end
    drop_orphaned_bonus_tiles(game_player)
  end

  def record_forfeit(game_player, klass, from, used)
    tile_name = klass.delete_suffix("Tile").downcase
    record_move(
      action: "forfeit_tile",
      deliberate: false,
      reversible: true,
      game_player: game_player,
      from: from,
      to: used.to_s,
      payload: { "klass" => klass },
      message: "#{game_player.player.handle} forfeited #{/\A[aeiou]/.match?(tile_name) ? "an" : "a"} #{tile_name} tile"
    )
  end

  # A Bonus tile needs 2 copies of its parent tile; losing one loses the Bonus tile too.
  def drop_orphaned_bonus_tiles(game_player)
    game_player.tiles = game_player.tiles.reject do |t|
      parent = Tiles::Location.constants.map { |c| Tiles::Location.const_get(c) }
        .find { |k| k.is_a?(Class) && k.new(0).bonus_tile_klass == t["klass"] }
      orphaned = parent && game_player.tiles.count { |o| o["klass"] == parent.name.demodulize } < 2
      record_forfeit(game_player, t["klass"], t["from"], t["used"]) if orphaned
      orphaned
    end
  end

  # A tile is subject to location forfeit unless it is the currently-active
  # tile, a Nomad tile (which expires by turn, never by location), or has no
  # source location.
  def forfeit_eligible?(tile, active_tile_klass)
    return false if tile["klass"] == active_tile_klass
    return false if Tiles::Tile.for_klass(tile["klass"])&.new(0)&.nomad_tile?
    !tile["from"].nil?
  end

  def source_adjacent?(game_player, loc)
    return false unless loc
    @game.board_contents.settlements_for(game_player.order).any? do |s_row, s_col|
      @game.board_contents.neighbors(s_row, s_col).any? { |nr, nc| Coordinate.new(nr, nc).to_key == loc }
    end
  end

  # Prefer-used forfeit: copies of the same klass are interchangeable, so when
  # some sources are still adjacent and some are not, reassign the `used` flags
  # within the klass group to the still-adjacent copies first — i.e. the
  # surviving copies become the unused ones, and the used copies are the ones
  # that go on to be forfeited. Returns the list of flag changes so the
  # redistribution can be replayed and undone.
  def prefer_used_forfeit!(game_player, active_tile_klass)
    changes = []
    eligible = (game_player.tiles || []).select { |t| forfeit_eligible?(t, active_tile_klass) }
    eligible.group_by { |t| t["klass"] }.each_value do |group|
      adjacent, forfeiting = group.partition { |t| source_adjacent?(game_player, t["from"]) }
      # Only a mixed group forces a forfeit choice; otherwise leave flags as-is.
      next if adjacent.empty? || forfeiting.empty?
      unused_first = group.map { |t| t["used"] }.sort_by { |used| used ? 1 : 0 }
      (adjacent + forfeiting).each_with_index do |tile, i|
        before, after = tile["used"], unused_first[i]
        next if before == after
        tile["used"] = after
        changes << { "from" => tile["from"], "before" => before, "after" => after }
      end
    end
    changes
  end

  # Records the prefer-used flag reassignment as a reversible move so that both
  # replay (forward) and undo (reverse) reproduce it. Ordered before the
  # forfeit_tile moves so undo restores forfeited tiles first, then corrects
  # every affected flag back to its pre-forfeit value. No log message: this is
  # internal bookkeeping, not a player-visible action.
  def record_used_redistribution(game_player, changes)
    record_move(
      action: "redistribute_tile_used",
      deliberate: false,
      reversible: true,
      game_player: game_player,
      payload: { "changes" => changes }
    )
  end

  # One tile from every adjacent location hex that still has tiles and isn't already held/taken from.
  def find_tile_pickups(game_player, row, col)
    held_locations = game_player.held_tile_locations
    taken_from = game_player.taken_from || []
    @game.board_contents.neighbors(row, col).filter_map do |adj_r, adj_c|
      klass = @game.board_contents.tile_klass(adj_r, adj_c)
      next unless klass && @game.board_contents.tile_qty(adj_r, adj_c) > 0
      tile_key = Coordinate.new(adj_r, adj_c).to_key
      next if held_locations.include?(tile_key) || taken_from.include?(tile_key)
      { key: tile_key, klass: klass }
    end
  end

  def apply_tile_pickup(game_player, row, col)
    find_tile_pickups(game_player, row, col).each { |tile| pick_up_tile(game_player, tile) }
  end

  def pick_up_tile(game_player, tile)
    qty_before = @game.board_contents.tile_qty(*Coordinate.from_key(tile[:key]))
    record_move(
      action: "pick_up_tile",
      deliberate: false,
      reversible: true,
      game_player: game_player,
      from: tile[:key],
      to: "player_#{game_player.order}",
      payload: { "klass" => tile[:klass], "qty_before" => qty_before },
      message: "#{game_player.player.handle} picked up #{/\A[AEIOU]/.match?(tile[:klass]) ? "an" : "a"} #{tile[:klass].delete_suffix("Tile")} tile at #{tile[:key]}"
    )
    @game.board_contents_will_change!
    @game.board_contents.decrement_tile(*Coordinate.from_key(tile[:key]))
    @emptied << tile[:key] if @game.board_contents.tile_qty(*Coordinate.from_key(tile[:key])).zero?
    game_player.receive_tile!(tile[:klass], from: tile[:key])
    game_player.taken_from = (game_player.taken_from || []) + [ tile[:key] ]
    tile_obj = Tiles::Tile.for_klass(tile[:klass])&.new(0)
    award_bonus_tile(game_player, tile[:klass], tile_obj)
    supply_before = game_player.supply_hash.dup
    tile_obj&.on_pickup(game_player:)
    game_player.supply_hash.each do |kind, qty_after|
      granted = qty_after - supply_before[kind].to_i
      next unless granted > 0
      record_move(
        action: "grant_meeple",
        deliberate: false,
        reversible: true,
        game_player: game_player,
        payload: { "kind" => kind, "qty" => granted },
        message: "#{game_player.player.handle} acquires #{ActionController::Base.helpers.pluralize(granted, kind)}"
      )
    end
    if tile_obj&.nomad_tile?
      if (scoring = tile_obj.pickup_score)
        goal, points = scoring
        # Score immediately and remove the tile
        game_player.tiles = (game_player.tiles || []).reject { |t| t["klass"] == tile[:klass] && t["from"] == tile[:key] }
        score_goal(game_player, goal, points, "#{game_player.player.handle} scored #{points} points from a #{tile[:klass].delete_suffix("Tile")} tile")
      else
        # Set expiry on the tile
        expires = @game.turn_number + @game.game_players.count
        game_player.tiles = (game_player.tiles || []).map do |t|
          if t["klass"] == tile[:klass] && t["from"] == tile[:key]
            t.merge("expires_on_turn" => expires)
          else
            t
          end
        end
      end
    end
  end

  # Collecting the 2nd copy of a tile that has a Bonus tile awards it (once, with no source
  # location, so it is never forfeited).
  def award_bonus_tile(game_player, klass, tile_obj)
    bonus = tile_obj&.bonus_tile_klass
    return unless bonus
    copies = (game_player.tiles || []).count { |t| t["klass"] == klass }
    return unless copies >= 2 && (game_player.tiles || []).none? { |t| t["klass"] == bonus }
    game_player.receive_tile!(bonus, from: nil)
    record_move(
      action: "grant_bonus_tile",
      deliberate: false,
      reversible: true,
      game_player: game_player,
      payload: { "klass" => bonus },
      message: "#{game_player.player.handle} collected the #{bonus.delete_suffix("Tile").titleize} tile"
    )
  end

  def check_ambassadors_goal(game_player, row, col)
    return unless Array(@game.goals).include?("ambassadors")
    adjacent_opponent = @game.board_contents.neighbors(row, col).any? do |nr, nc|
      p = @game.board_contents.player_at(nr, nc)
      p && p != game_player.order
    end
    return unless adjacent_opponent
    score_goal(game_player, "ambassadors", 1,
      "#{game_player.player.handle} scored 1 point (Ambassadors)")
  end

  def check_shepherds_goal(game_player, row, col, terrain)
    return unless Array(@game.goals).include?("shepherds")
    no_adjacent_empty = @game.board_contents.neighbors(row, col).none? do |nr, nc|
      @game.board_contents.empty?(nr, nc) && @game.board_contents.terrain_at(nr, nc) == terrain
    end
    return unless no_adjacent_empty
    score_goal(game_player, "shepherds", 2,
      "#{game_player.player.handle} scored 2 points (Shepherds)")
  end

  # 1 point for the first build in each board section during your own turn (not Canoe or Silo).
  def check_rovers_goal(game_player, row, col)
    return unless Array(@game.goals).include?("rovers")
    return if %w[canoe silo].include?(@game.turn_phase.type)
    section = row / 10 * 2 + col / 10
    built_in = game_player.supply["rovers"] || []
    return if built_in.include?(section)
    game_player.supply["rovers"] = built_in + [ section ]
    score_goal(game_player, "rovers", 1, "#{game_player.player.handle} scored 1 point (Rovers)")
  end

  # A build or move leaving 4+ of your settlements on a row nobody has marked turns a settlement
  # from your supply into that row's marker (scores 4 for Mayors).
  def check_mayors_goal(game_player, row)
    return unless Array(@game.goals).include?("mayors") && game_player.settlements_remaining?
    players = @game.game_players.map { |gp| gp.id == game_player.id ? game_player : gp }
    return if players.any? { |gp| Array(gp.supply["mayors"]).include?(row) }
    return if @game.board_contents.settlements_for(game_player.order).count { |r, _| r == row } < 4
    game_player.supply["mayors"] = Array(game_player.supply["mayors"]) + [ row ]
    game_player.decrement_supply!
    payload = { "row" => row }
    payload["triggered_ending"] = true if trigger_ending_if_supply_empty(game_player, game_player.owed_temple_pieces)
    record_move(
      action: "claim_mayor", deliberate: false, reversible: true, game_player: game_player, payload: payload,
      message: "#{game_player.player.handle} claims Mayor of row #{row}"
    )
  end

  def check_families_goal(game_player)
    return unless Array(@game.goals).include?("families")
    builds = @game.turn_phase.builds
    # Only the first 3 mandatory builds count (Temple builds never do), where each was built, not
    # where Plateaus moved it.
    return unless builds.size == 3 && straight_line?(builds)
    score_goal(game_player, "families", 2,
      "#{game_player.player.handle} scored 2 points (Families)")
  end

  def straight_line?(positions)
    a, b, c = positions
    [ [ a, b, c ], [ a, c, b ], [ b, a, c ] ].any? do |p1, p2, p3|
      in_same_direction?(p1, p2, p3)
    end
  end

  def in_same_direction?(p1, p2, p3)
    BoardState::STRAIGHT_LINES.any? do |steps|
      dr1, dc1 = steps[p1[0] % 2]
      mid = [ p1[0] + dr1, p1[1] + dc1 ]
      next false unless mid == p2
      dr2, dc2 = steps[p2[0] % 2]
      far = [ p2[0] + dr2, p2[1] + dc2 ]
      far == p3
    end
  end

  def score_goal(game_player, goal, points, message)
    record_move(
      action: "score_goal",
      deliberate: false,
      reversible: true,
      game_player: game_player,
      payload: { "goal" => goal, "score" => points },
      message: message
    )
    game_player.bonus_scores = (game_player.bonus_scores || {}).merge(
      goal => (game_player.bonus_scores&.dig(goal) || 0) + points
    )
  end

  def lock_terrain!(terrain, before)
    phase = @game.turn_phase
    return if phase.chosen_terrain
    @game.turn_phase = phase.with_chosen_terrain(terrain)
    # Choosing Swamp on a dual card costs one of the mandatory settlements.
    # Only the regular builds are cut; Temple pieces still owed are not.
    owed_only = @game.mandatory_count <= @game.current_player.owed_temple_pieces.size
    @game.mandatory_count = [ @game.mandatory_count - 1, 0 ].max if terrain == "B" && !owed_only
  end

  def reset_to_mandatory
    ct = @game.current_action["chosen_terrain"]
    @game.current_player.clear_copy!
    @game.turn_phase = TurnPhase::MandatoryBuildPhase.new(chosen_terrain: ct)
    @game.clamp_mandatory_to_supply!(@game.current_player)
  end

  def begin_copied_action(game_player, klass_name, mode)
    tile_obj = Tiles::Tile.for_klass(klass_name).new(0)
    if tile_obj.crossroads_tile?
      game_player.supply["extra_cards"] = game_player.extra_cards + 1
      game_player.mark_tile_used!(klass_name)
    elsif tile_obj.cathedral_tile?
      begin_cathedral(game_player, mode)
    elsif tile_obj.fort_tile?
      begin_fort(game_player)
    else
      type = klass_name.delete_suffix("Tile").downcase
      phase = build_selected_phase(type, klass_name, tile_obj, {})
      phase_result = @game.turn_phase.transition(
        TurnPhase::Events::TileActionSelected.new,
        TurnPhase::Facts::TileActionSelection.new(selected_phase: phase)
      )
      @game.turn_phase = phase_result.next_phase
    end
  end

  def has_crossroads_tile?(game_player)
    (game_player.tiles || []).any? { |t| t["klass"] == "CrossroadsTile" }
  end

  def effective_terrain(player)
    current_phase = @game.turn_phase
    current_phase.chosen_terrain || (player.hand_terrains.size == 1 ? player.hand_terrains.first : nil)
  end

  def log_piece_movement_steps(action:, game_player:, from_row:, from_col:, path:, payload:, message_piece:)
    current = Coordinate.new(from_row, from_col)
    path.each do |to_row, to_col|
      destination = Coordinate.new(to_row, to_col)

      record_move(
        action: action,
        deliberate: true,
        reversible: true,
        game_player: game_player,
        from: current.to_key,
        to: destination.to_key,
        payload: payload,
        message: "#{game_player.player.handle} moved their #{message_piece} to #{destination.to_key}"
      )
      @game.board_contents_will_change!
      @game.board_contents.move_settlement(current.row, current.col, destination.row, destination.col)
      current = destination
      after_piece_moved(game_player, current.row, current.col)
    end
  end

  # What every move of a piece already on the board triggers, at every step of a multi-hex move
  # (a move is not a build: no build goals).
  def after_piece_moved(game_player, row, col)
    apply_tile_forfeit(game_player)
    apply_tile_pickup(game_player, row, col)
    check_mayors_goal(game_player, row)
  end

  # The shared mutation primitives a Sub-phase's #click calls to carry out its
  # action (State pattern: the phase orchestrates, the engine owns these shared
  # steps). Defined among the privates above; re-exposed here as the phase-
  # facing interface. Also called by the engine's own turn-level gestures
  # (select_action, end_turn, activate_fort_tile, ...) that no single phase owns.
  public :capture_undo_snapshot, :record_move, :advance_silo, :reset_to_mandatory, :apply_tile_forfeit,
         :lock_terrain!, :apply_tile_pickup, :log_piece_movement_steps,
         :check_families_goal, :check_ambassadors_goal, :check_shepherds_goal, :check_rovers_goal,
         :check_mayors_goal, :after_piece_placed, :after_piece_moved
end
