class GamesController < ApplicationController
  TABLE_GONE = "That table is no longer available".freeze

  GAME_ACTIONS = %i[
    action select_action end_turn undo_move undo_max_moves end_tile_action activate_tile
    remove_meeple select_meeple silo_choice choose_temple_piece skip_canoe confirm_canoe
  ].freeze

  before_action :require_game_playing, only: GAME_ACTIONS
  before_action :require_current_player, only: GAME_ACTIONS
  after_action :broadcast_game_update, only: GAME_ACTIONS
  around_action :log_game_action_timing, only: GAME_ACTIONS

  def new
    @game = Game.new
    @defaults = Current.user.game_defaults
    @picks = GameSetup.picks(nil)
    prefill_rematch if params[:rematch]
    apply_temple_default
  end

  # One board as the New Game map draws it. Saves nothing.
  def preview
    id = Integer(params[:board].to_s, exception: false)
    return head :not_found unless Game::BOARD_IDS.values.flatten.include?(id)

    game = Game.preview("boards" => [ [ id, params[:rotated] == "1" ? 1 : 0 ], nil, nil, nil ])
    expires_in 1.hour
    render partial: "games/quadrant", locals: { game:, quadrant: game.board.map.first, index: 0 }
  end

  def create
    @game = Game.new(create_game_params)
    if (shortage = GameSetup.shortage(@game.setup))
      @game.errors.add(:base, shortage)
      return render_new_with_errors
    end
    open_table { render_new_with_errors }
  end

  # An ended game's setup, shown before opening a table that plays it again (see GameCopy).
  def copy
    return table_gone unless find_copy_source
    @game = Game.new
    @defaults = Current.user.game_defaults
  end

  def create_copy
    options = find_copy_source
    return table_gone unless options
    @game = Game.new(table_params.merge(options:))
    open_table { render_copy_with_errors }
  end

  def show
    @game = Game.find_by(id: params[:id])
    return table_gone if @game.nil?
    return show_table if @game.waiting?
    @game.instantiate
    @my_player = @game.game_players.find { |gp| gp.player == Current.user }
    # Always HTML: a Turbo form's redirect to here carries its turbo-stream Accept header, and a
    # stream response would be appended to the page the form was on (the dashboard).
    render :show, formats: :html, locals: { game: @game, my_player: @my_player }
  end

  # What happened since my last turn, for replay_controller.js.
  def replay
    game = Current.user.games.find(params[:id])
    render json: TurnReplay.new(game, game.game_players.find_by!(player: Current.user))
  end

  # ACTION - do a part of a turn by a player. Either
  # 1. move a piece from the board to my supply as part of the mandatory action
  # 2. use a tile that I have to build a settlement on the board
  # 3. use a tile that I have to move a piece on the board
  def action
    TurnEngine.new(@game).click(
      Coordinate.new(action_params[:build_row], action_params[:build_col])
    )
    respond_to do |format|
      format.html { head :no_content }
      format.turbo_stream { head :no_content }
    end
  end

  def select_action
    TurnEngine.new(@game).select_action(params[:action_type])
    respond_to do |format|
      format.html { redirect_to @game }
      format.turbo_stream { head :no_content }
    end
  end

  def end_turn
    Rails.logger.debug("END TURN action")
    engine = TurnEngine.new(@game)
    engine.end_turn if engine.turn_endable?
    respond_to do |format|
      format.html { redirect_to @game }
      format.turbo_stream { head :no_content }
    end
  end

  def join
    @game = Game.find_by(id: params[:id])
    return table_gone if @game.nil?
    # Locked so two joiners (or a join and a cancel) can't both win.
    error = @game.with_lock do
      if !@game.joinable_by?(Current.user)
        TABLE_GONE
      else
        @game.add_player(Current.user)
        "Unable to join game" unless @game.save
      end
    end
    if error
      redirect_to dashboard_path, alert: error
      return
    end
    log_table_joined
    # MVP: 2 players every game, so just start it now
    @game.start
    GameBroadcaster.new(@game).dashboard
    GameBroadcaster.new(@game).next_games
    GameBroadcaster.new(@game).redirect(@game.opener) # nobody has the game page open yet, so no game broadcast
    redirect_to game_path(@game)
  rescue ActiveRecord::RecordNotFound # canceled or declined while we waited for the lock
    table_gone
  end

  # The invited player turns the invitation down, which removes the table.
  def decline
    game = Game.find_by(id: params[:id])
    return table_gone if game.nil?
    owner = nil
    declined = game.with_lock do
      owner = game.opener # loads game_players, still needed for the dashboards once destroyed
      game.waiting? && game.invited_user_id == Current.user.id && game.destroy
    end
    return table_gone unless declined
    GameBroadcaster.new(game).dashboard
    Notifier.declined(owner, Current.user.handle)
    redirect_to dashboard_path, notice: "Invitation declined"
  rescue ActiveRecord::RecordNotFound
    table_gone
  end

  # Opener withdraws a table nobody has joined yet.
  def cancel
    game = Game.find_by(id: params[:id])
    return table_gone if game.nil?
    canceled = game.with_lock do
      game.waiting? && game.opener == Current.user && game.destroy
    end
    if canceled
      GameBroadcaster.new(game).dashboard
      redirect_to dashboard_path, notice: "Table canceled"
    else
      redirect_to dashboard_path, alert: "Unable to cancel table"
    end
  rescue ActiveRecord::RecordNotFound # declined while we waited for the lock
    table_gone
  end

  def undo_move
    Rails.logger.debug("UNDO MOVE action")
    engine = TurnEngine.new(@game)
    engine.undo_last_move if engine.undo_allowed?
    respond_to do |format|
      format.html { redirect_to @game }
      format.turbo_stream { head :no_content }
    end
    GameBroadcaster.new(@game).sound("undo")
  end

  def undo_max_moves
    Rails.logger.debug("UNDO MAX MOVES action")
    engine = TurnEngine.new(@game)
    engine.undo_max if engine.undo_allowed?
    respond_to do |format|
      format.html { redirect_to @game }
      format.turbo_stream { head :no_content }
    end
    GameBroadcaster.new(@game).sound("undo")
  end

  def end_tile_action
    TurnEngine.new(@game).end_tile_action
    respond_to do |format|
      format.html { redirect_to @game }
      format.turbo_stream { head :no_content }
    end
  end

  # Uses a held tile that has its own button: Outpost, Fort, Cathedral, Bazaar or Spy Network.
  # tile is the tile's klass; copy, mode and via pick one of the choices it offers.
  def activate_tile
    TurnEngine.new(@game).activate_tile(params[:tile], params[:copy].presence, params[:mode].presence, params[:via].presence)
    respond_to do |format|
      format.html { head :no_content }
      format.turbo_stream { head :no_content }
    end
  end

  def confirm_canoe
    TurnEngine.new(@game).confirm_canoe
    respond_to do |format|
      format.html { head :no_content }
      format.turbo_stream { head :no_content }
    end
  end

  def skip_canoe
    TurnEngine.new(@game).skip_canoe
    respond_to do |format|
      format.html { head :no_content }
      format.turbo_stream { head :no_content }
    end
  end

  def silo_choice
    TurnEngine.new(@game).silo_choice(params[:mode])
    respond_to do |format|
      format.html { head :no_content }
      format.turbo_stream { head :no_content }
    end
  end

  def choose_temple_piece
    TurnEngine.new(@game).choose_temple_piece(params[:piece])
    respond_to do |format|
      format.html { head :no_content }
      format.turbo_stream { head :no_content }
    end
  end

  def remove_meeple
    coord = Coordinate.new(params[:row], params[:col])
    TurnEngine.new(@game).remove_meeple(coord)
    respond_to do |format|
      format.html { head :no_content }
      format.turbo_stream { head :no_content }
    end
  end

  def select_meeple
    coord = Coordinate.new(params[:row], params[:col])
    TurnEngine.new(@game).select_meeple(coord)
    respond_to do |format|
      format.html { head :no_content }
      format.turbo_stream { head :no_content }
    end
  end

  def resign
    game = Game.find(params[:id])
    game_player = game.game_players.find_by(player: Current.user)
    game_player&.resign!(message: "#{game_player.player.handle} resigned", deliberate: true)
    redirect_to game_path(game)
  end

  # An opponent claims victory once the current player's clock has flagged
  # (server-side check via Game#claimable_by? — never trust the client).
  def claim_victory
    game = Game.find(params[:id])
    if game.claimable_by?(Current.user)
      flagged_player = game.current_player
      claimant = game.game_players.find_by(player: Current.user)
      flagged_player.resign!(
        message: "#{flagged_player.player.handle} ran out of time — #{claimant.player.handle} claimed victory",
        deliberate: true,
        by: claimant
      )
    end
    redirect_to game_path(game)
  end

  private

  def table_gone
    redirect_to dashboard_path, alert: TABLE_GONE
  end

  # A table nobody has joined yet has no board to show: describe the invitation instead.
  def show_table
    @opener = @game.opener
    reserved = @game.invited_user_id && ![ @game.invited_user_id, @opener&.id ].include?(Current.user.id)
    return table_gone if reserved || @opener.nil?
    render :table, formats: :html
  end

  def realtime_create_error
    if Current.user.in_realtime_game?
      "You are already in a real-time game"
    elsif Current.user.realtime_table_limit_reached?
      "You already have #{User::REALTIME_TABLE_LIMIT} unstarted real-time tables"
    end
  end

  def log_table_opened
    game_player = @game.game_players.find_by(player: Current.user)
    @game.move_count = (@game.move_count || 0) + 1
    @game.moves.create!(
      order: @game.move_count,
      game_player: game_player,
      action: "open_table",
      message: "#{game_player.player.handle} opened the table",
      deliberate: true,
      reversible: false
    )
    @game.move_count += 1
    @game.moves.create!(
      order: @game.move_count,
      action: "game_options",
      message: "Game options: #{game_options_message}",
      deliberate: true,
      reversible: false
    )
    @game.save!
  end

  def game_options_message
    no_decree = "Decree: None" unless @game.options["decree"]
    [ speed_message, @game.options_label, no_decree ].compact.join(" · ")
  end

  def speed_message
    return "Untimed" unless @game.timed?
    speed = Game::SPEEDS.fetch(@game.speed)
    "#{@game.speed.capitalize} (#{speed[:bank_ms] / 60_000} min + #{speed[:increment_ms] / 1_000} s/turn)"
  end

  def log_table_joined
    game_player = @game.game_players.find_by(player: Current.user)
    @game.move_count = (@game.move_count || 0) + 1
    @game.moves.create!(
      order: @game.move_count,
      game_player: game_player,
      action: "join_table",
      message: "#{game_player.player.handle} joined the table",
      deliberate: true,
      reversible: false
    )
    @game.save!
  end

  def require_game_playing
    @game = Current.user.games.find(params[:id])
    head :no_content unless @game.playing?
  end

  def require_current_player
    head :no_content unless @game.game_players.find_by(player: Current.user) == @game.current_player
  end

  def broadcast_game_update
    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    GameBroadcaster.new(@game).game_update
  ensure
    log_game_timing("broadcast", started_at)
  end

  def log_game_action_timing
    @game_action_name = action_name
    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    yield
  ensure
    log_game_timing("request", started_at)
  end

  def log_game_timing(stage, started_at)
    return unless started_at

    duration_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at) * 1000).round
    Rails.logger.info("[PERF-game] game_id=#{@game&.id} action=#{@game_action_name} stage=#{stage} duration_ms=#{duration_ms}")
  end

  # The Rematch link in the "game ended" email: same opponent and options, nothing created yet.
  def prefill_rematch
    previous = Current.user.games.find_by(id: params[:rematch])
    opponent = previous && previous.players.where.not(id: Current.user.id).first
    return unless opponent

    @defaults = @defaults.merge(previous.options.slice("expansions", "nomads_sword")).merge(
      "speed" => previous.realtime? ? "realtime" : previous.speed.to_s,
      "decree" => previous.options["decree"].to_s,
      "temple" => previous.options["temple"] || "allowed")
    @game.options = previous.options.slice("setup")
    @picks = GameSetup.picks(@game.setup)
    if User.invitable.exists?(opponent.id)
      @game.invited_user = opponent
    else
      flash.now[:alert] = "#{opponent.handle} isn't accepting invitations"
    end
  end

  # The Temple option is the Temple board's checkbox here: Never leaves it out, Always puts it on the map.
  def apply_temple_default
    return if @game.setup_pool || !@defaults["expansions"].include?("marshlands")
    boards = @picks["boards"]
    return if boards.any? { |id, _| id == Game::TEMPLE_BOARD_ID }

    case @defaults["temple"]
    when "never" then @left_out = { "boards" => [ Game::TEMPLE_BOARD_ID ] }
    when "always"
      open = boards.each_index.reject { |i| boards[i] }.sample
      boards[open] = [ Game::TEMPLE_BOARD_ID, rand(2) ] if open
    end
  end

  # Re-show New Game with what was submitted.
  def render_new_with_errors
    @defaults = Current.user.game_defaults.merge(Game.defaults_from_params(params.fetch(:game, {})))
    sword = params.dig(:game, :options, :nomads_sword)
    @defaults["nomads_sword"] = sword == "1" if sword
    @picks = GameSetup.picks(@game.setup)
    # Checks are kept in expansions that are off, too.
    unchecked = params.fetch(:game, {}).permit(setup: { unchecked: { boards: [], goals: [], tasks: [] } }).to_h.dig("setup", "unchecked") || {}
    @left_out = GameSetup.left_out(@game.setup, @defaults["expansions"])
      .merge(unchecked) { |_, on, off| on + off }
    render :new, status: :unprocessable_content
  end

  def action_params
    params.permit(:id, :build_row, :build_col)
  end

  # Saves and announces the new table in @game; the block re-shows the form it came from when refused.
  def open_table
    if @game.realtime? && (error = realtime_create_error)
      @game.errors.add(:base, error)
      return yield
    end
    if (refuser = refused_invitee)
      @game.errors.add(:base, "#{refuser.handle} isn't accepting invitations")
      return yield
    end
    @game.add_player(Current.user)
    respond_to do |format|
      if @game.save
        log_table_opened
        Notifier.invited(@game)
        GameBroadcaster.new(@game).dashboard
        format.html { redirect_to dashboard_path, notice: "Game created" }
        format.json { render :show, status: :created, location: @game }
      else
        format.html { yield }
        format.json { render json: @game.errors, status: :unprocessable_content }
      end
    end
  end

  # The options for a copy of params[:id], or nil when it can't be copied.
  def find_copy_source
    @source = Game.find_by(id: params[:id])
    @source && GameCopy.options(@source)
  end

  def render_copy_with_errors
    @defaults = Current.user.game_defaults.merge("speed" => params.dig(:game, :speed).to_s)
    render :copy, formats: :html, status: :unprocessable_content
  end

  def create_game_params
    game = params.fetch(:game, {})
    options = Game.sanitize_options(game.fetch(:options, {}))
    setup = submitted_setup(options["expansions"])
    # A Nomads board picked by hand draws Nomad tiles even with the expansion off.
    if setup && setup["boards"].compact.any? { |id, _| Game::NOMAD_BOARD_IDS.include?(id) }
      options["nomads_sword"] = game.dig(:options, :nomads_sword) == "1"
    end
    table_params.merge(options: options.merge({ "setup" => setup }.compact))
  end

  def table_params
    game = params.fetch(:game, {})
    speed = game.permit(:speed)[:speed].presence
    {
      state: "waiting",
      name: game.permit(:name)[:name],
      realtime: speed == "realtime",
      speed: speed == "realtime" ? nil : speed,
      invited_user_id: invitee_id(game.permit(:invited_user_id)[:invited_user_id])
    }
  end

  def submitted_setup(expansions)
    raw = params.dig(:game, :setup)
    GameSetup.from_params(raw, expansions) if raw
  end

  # A blank, unknown or own id means an open table; see refused_invitee for real players who can't be invited.
  def invitee_id(raw)
    User.invitable.where.not(id: Current.user.id).find_by(id: raw)&.id
  end

  def refused_invitee
    user = User.where.not(id: Current.user.id).find_by(id: params.dig(:game, :invited_user_id))
    user unless user.nil? || User.invitable.exists?(user.id)
  end
end
