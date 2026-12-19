# == Schema Information
#
# Table name: games
#
#  id                :bigint           not null, primary key
#  board_contents    :json
#  boards            :json
#  completed_at      :datetime
#  current_action    :json
#  deck              :json
#  decree            :json
#  discard           :json
#  end_trigger_count :integer          default(0), not null
#  goals             :json
#  interrupts        :json             not null
#  mandatory_count   :integer
#  move_count        :integer
#  options           :json             not null
#  realtime          :boolean          default(FALSE), not null
#  removed_terrain   :string
#  scores            :json
#  speed             :string
#  state             :string
#  stone_walls       :integer          default(25), not null
#  tasks             :json
#  turn_number       :integer          default(0), not null
#  turn_started_at   :datetime
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  current_player_id :integer
#  invited_user_id   :bigint
#
# Indexes
#
#  index_games_on_current_player_id  (current_player_id)
#  index_games_on_invited_user_id    (invited_user_id)
#
# Foreign Keys
#
#  fk_rails_...  (invited_user_id => users.id)
#
class Game < ApplicationRecord
  STATES = [ "waiting", "playing", "completed" ]
  DECK = "C" * 5 + "D" * 5 + "F" * 5 + "G" * 5 + "T" * 5
  # Marshlands dual cards: Swamp (B) or the other terrain. Choosing Swamp makes the mandatory action 2 settlements.
  MARSHLANDS_CARDS = %w[CB DB FB GB TB].freeze
  MANDATORY_COUNT = 3
  SETTLEMENTS_PER_PLAYER = 40
  SPEEDS = {
    "blitz" => { bank_ms: 300_000, increment_ms: 30_000 },
    "normal" => { bank_ms: 600_000, increment_ms: 60_000 }
  }.freeze

  # Expansions offered on the new-game form. Only `enabled` ones can be chosen.
  EXPANSIONS = {
    "nomads" => { label: "Nomads", enabled: true },
    "crossroads" => { label: "Crossroads", enabled: true },
    "marshlands" => { label: "Marshlands", enabled: true },
    "harvest" => { label: "Harvest", enabled: true }
  }.freeze
  # Decree choices that draw a random decree, in `percent` of games.
  RANDOM_DECREES = {
    "sometimes" => { label: "Sometimes (50%)", percent: 50 },
    "usually" => { label: "Usually (80%)", percent: 80 },
    "random" => { label: "Random", percent: 100 }
  }.freeze
  # The Emperor's Choice decrees: `description` is the player-facing rule text shown in the game.
  DECREES = {
    "island" => {
      label: "Island",
      description: "A second, separate board sits beside the map. Settlements can be built on it, " \
                   "and moved to and from it, like any other hex. Its sea rim counts as water."
    },
    "volcano" => {
      label: "Volcano",
      description: "At the end of the game before final scoring, each player in turn order removes one third " \
                   "(rounding up) of their settlements from the game board section with the volcano."
    },
    "ferry" => {
      label: "Ferry",
      description: "Move one of your settlements adjacent to the body of water with the ferry token to any " \
                   "empty hex adjacent to that same body of water."
    },
    "caves" => {
      label: "Caves",
      description: "Move a settlement adjacent to a Cave to any eligible hex adjacent to any Cave."
    },
    "capitol" => {
      label: "Capitol",
      description: "On boards 2, 7 and 21 a Castle becomes a Capitol (or one random Castle, if none of them is in play). " \
                   "Capitol is a scoring goal: 1 point for each of your settlements 1 or 2 hexes away from a Capitol."
    },
    "spy_network" => {
      label: "Spy Network",
      description: "Use one location tile of the opponent to your right."
    },
    "plateaus" => {
      label: "Plateaus",
      description: "You may move every build to an empty adjacent mountain hex."
    },
    "native_soil" => {
      label: "Native Soil",
      description: "At the start of the game one terrain was taken out of the deck. Every turn, " \
                   "each player may play that terrain as if it were in their hand."
    }
  }.freeze
  # The permanent tile each of these decrees gives every player.
  DECREE_TILES = { "ferry" => "FerryTile", "caves" => "CaveTile", "spy_network" => "SpyNetworkTile" }.freeze
  TEMPLE_BOARD_ID = 16
  TEMPLE_CHOICES = %w[never allowed always].freeze
  DEFAULT_OPTIONS = {
    "expansions" => EXPANSIONS.keys,
    "nomads_sword" => true,
    "temple" => "allowed"
  }.freeze

  # The expansion options a New Game or profile form submitted, keeping only known values.
  def self.sanitize_options(raw)
    allowed = EXPANSIONS.select { |_, e| e[:enabled] }.keys
    expansions = Array(raw.permit(expansions: [])[:expansions]) & allowed
    options = { "expansions" => expansions }
    options["nomads_sword"] = raw[:nomads_sword] == "1" if expansions.include?("nomads")
    options["temple"] = raw[:temple] if expansions.include?("marshlands") && TEMPLE_CHOICES.include?(raw[:temple])
    options["decree"] = raw[:decree] if DECREES.key?(raw[:decree]) || RANDOM_DECREES.key?(raw[:decree])
    options
  end

  # A form's game params in the shape of User#game_defaults ("" = untimed / no decree).
  def self.defaults_from_params(game_params)
    speed = game_params[:speed].to_s
    options = sanitize_options(game_params.fetch(:options, {}))
    options.merge("speed" => speed == "realtime" || SPEEDS.key?(speed) ? speed : "", "decree" => options["decree"].to_s)
  end

  has_many :game_players, dependent: :destroy
  has_many :players, through: :game_players, dependent: :delete_all
  has_many :moves, dependent: :destroy
  has_many :chat_messages, dependent: :destroy
  belongs_to :current_player, class_name: "GamePlayer", optional: true
  belongs_to :invited_user, class_name: "User", optional: true

  serialize :board_contents, coder: BoardState

  validates :state, inclusion: { in: STATES }
  validates :speed, inclusion: { in: SPEEDS.keys }, allow_nil: true

  attr_accessor :board

  # Every way the turn can pass ends in a current_player change. Remembered on save and sent on
  # commit, because saved_change_to_* only describes the last save of a transaction.
  after_save { @turn_passed = true if saved_change_to_current_player_id? }
  # What the players' dashboards need: :list when the game starts or ends, :row when only the turn passed.
  after_save do
    if saved_change_to_state? then @my_games_stale = :list
    elsif saved_change_to_current_player_id? then @my_games_stale ||= :row
    end
  end
  after_commit :notify_turn
  after_rollback { @turn_passed = false }

  after_find do |_game|
    update(state: "waiting") unless state
  end

  def expansion?(name)
    options.fetch("expansions", []).include?(name)
  end

  # Holds "your turn" while the block moves the turn around, then sends it once for the result.
  def announce_turn_afterwards
    @holding_turn_notice = true
    yield
    @holding_turn_notice = @turn_passed = false
    Notifier.your_turn(self) if playing? && current_player
  ensure
    @holding_turn_notice = false
  end

  # No clock and no expectation that anyone is waiting right now.
  def untimed? = speed.nil? && !realtime?

  # The player who opened the table: the first one seated.
  def opener
    game_players.min_by(&:id)&.player
  end

  # Whether `user` may take the second seat at this table right now. Single
  # source of truth for join checks and the real-time listing.
  def joinable_by?(user)
    return false unless waiting? && opener && opener != user
    return false if invited_user_id && invited_user_id != user.id
    return true unless realtime?
    opener.on_dashboard? && !opener.in_realtime_game? && !user.in_realtime_game?
  end

  def add_player(user)
    players << user
  end

  def reset_players
    game_players.each do |gp|
      gp.update(order: nil, hand: nil, supply: nil, tiles: nil, taken_from: nil)
    end
  end

  scope :playing, -> { where(state: "playing") }
  scope :waiting, -> { where(state: "waiting") }
  scope :completed, -> { where(state: "completed") }

  def playing?
    state.to_s == "playing"
  end

  # Whose turn it really is: during Canoe reactions current_player is the reactor, and the
  # player whose turn was interrupted is the bottom of the interrupt stack.
  def turn_player_id
    order = interrupts.first&.dig("return_order")
    order ? game_players.find { |g| g.order == order }&.id : current_player_id
  end

  def island?
    decree&.dig("name") == "island"
  end

  def decree_info = DECREES[decree&.dig("name")]

  def volcano? = decree&.dig("name") == "volcano"

  def ferry? = decree&.dig("name") == "ferry"

  def caves? = decree&.dig("name") == "caves"

  def plateaus? = decree&.dig("name") == "plateaus"

  def capitol? = decree&.dig("name") == "capitol"

  def capitol_hexes
    decree["hexes"] if capitol?
  end

  def cave_hexes
    decree["hexes"] if caves?
  end

  def ferry_hex
    decree["hex"] if ferry?
  end

  def volcano_hex
    decree["hex"] if volcano?
  end

  # What the player has in the volcano's board section: settlements, meeples and City Hall hexes.
  def volcano_pieces_for(order)
    vr, vc = volcano_hex
    board_contents.settlements_for(order).select { |r, c| r / 10 == vr / 10 && c / 10 == vc / 10 }
  end

  # City Hall hexes count towards the third but cannot be removed.
  def volcano_removable_for(order)
    volcano_pieces_for(order).reject { |r, c| board_contents.city_hall_at?(r, c) }
  end

  def volcano_due_for(order)
    [ (volcano_pieces_for(order).size + 2) / 3, volcano_removable_for(order).size ].min
  end

  def native_soil? = decree&.dig("name") == "native_soil"

  # The terrain every player may play, in addition to their hand (Native Soil decree).
  def native_soil
    decree["terrain"] if native_soil?
  end

  def waiting?
    state.to_s == "waiting"
  end

  def completed?
    state.to_s == "completed"
  end

  CHAT_OPEN_AFTER_COMPLETION = 10.minutes

  def chat_open?
    !completed? || (completed_at.present? && Time.current < completed_at + CHAT_OPEN_AFTER_COMPLETION)
  end

  def start(safe = true, options = {})
    if game_players.count < 2
      Rails.logger.warn "Cannot start game with less than 2 players"
      return false
    end
    if safe
      # Ensure we have a valid state to start from
      if !waiting?
        Rails.logger.warn "Cannot start game in state #{state}"
        return false
      end
    else
      Rails.logger.debug "FORCING start of game #{id} in state #{state}"
      reset_players
      self.moves.destroy_all
    end
    self.state = "playing"
    self.move_count = (move_count || 0) + 1
    moves.build(order: move_count, action: "start_game", message: "Game started.", deliberate: false, reversible: false)
    self.mandatory_count = MANDATORY_COUNT
    select_boards(options)
    initialize_terrain_deck
    select_decree
    populate_boards(options)
    select_goals
    remove_scouts_terrain if Array(goals).include?("scouts")
    select_tasks
    populate_player_supplies
    deal_terrain_cards
    choose_start_player
    start_clocks
    self.current_action = { "type" => "mandatory" }
    save
  end

  def restart(options = {})
    if User.count < 2
      Rails.logger.fatal "Cannot restart game with less than 2 users in the system"
      return false
    end
    self.moves.destroy_all
    self.discard ? self.discard.clear : self.discard = terrain_cards
    self.removed_terrain = nil
    self.scores ? self.scores.clear : self.scores = {}
    @board = nil
    start(false, options)
  end

  def ending?
    end_trigger_count > 0
  end

  # Harvest: [row, col] of every Silo hex on the board.
  def silo_hexes
    instantiate.map.each_with_index.flat_map do |section, i|
      section.silver_hexes.select { |h| h[:k] == "Silo" }.map { |h| overall_location(i, h[:r], h[:c]) }
    end
  end

  # Silo hexes with at least one of the player's settlements next to them.
  def silos_for(order)
    mine = board_contents.settlements_for(order)
    silo_hexes.count { |row, col| (board_contents.neighbors(row, col) & mine).any? }
  end

  def turn_state(engine = TurnEngine.new(self))
    return "Waiting for players" if waiting?
    return "Game has ended" if completed?
    engine.turn_state
  end

  def turn_phase
    TurnPhase.deserialize(current_action)
  end

  # Phases that don't track the locked terrain (Sword, Resettlement, ...) would drop it;
  # carry it in current_action so reset_to_mandatory can restore it.
  def turn_phase=(phase)
    data = phase.serialize
    locked = current_action&.dig("chosen_terrain")
    data = data.merge("chosen_terrain" => locked) if locked && !data.key?("chosen_terrain")
    self.current_action = data
  end

  def my_turn?(user)
    playing? && current_player&.player == user
  end

  def timed?
    speed.present?
  end

  # Live remaining bank for game_player, in ms. Only the current player's
  # clock ticks, and only after their first deliberate move of the game
  # (clock_started_at); everyone else just sees their stored value.
  def time_remaining_for(game_player)
    stored = game_player.time_remaining_ms.to_i
    return stored unless playing? && game_player == current_player && game_player.clock_started_at.present?
    window_start = [ turn_started_at, game_player.clock_started_at ].compact.max
    elapsed_ms = ((Time.current - window_start) * 1000).to_i
    stored - elapsed_ms
  end

  def flagged?(game_player)
    timed? && playing? && game_player == current_player && time_remaining_for(game_player) <= 0
  end

  # Whether game_player's clock is ticking right now: their turn AND they've
  # made their first real game move (clock_started_at is stamped only by
  # TurnEngine#record_move on the first deliberate move — opening or joining
  # a table never starts a clock). Drives the countdown display.
  def clock_running_for?(game_player)
    timed? && playing? && game_player == current_player && game_player.clock_started_at.present?
  end

  # View logic lives here, not in the controller/view: an opponent may claim
  # victory once the current player is flagged.
  def claimable_by?(user)
    potential_claimant?(user) && flagged?(current_player)
  end

  # An opponent (non-current, unresigned player) in a live timed game: the set
  # of viewers who *could* claim victory once the current player flags. The
  # claim button is rendered hidden for them so clock_controller can reveal it
  # the instant the clock runs out, with no server broadcast (only the current
  # player can move on their own turn, so an idle flag emits none).
  def potential_claimant?(user)
    return false unless timed? && playing? && current_player
    game_player = game_players.find { |gp| gp.player == user }
    game_player.present? && game_player != current_player && !game_player.resigned?
  end

  # Short badge for dashboard listings, e.g. "⚡ Blitz 3+15", so nobody joins
  # a timed table unknowingly.
  def speed_label
    return "Real Time" if realtime?
    return nil unless timed?
    bank_min = SPEEDS[speed][:bank_ms] / 60_000
    increment_sec = SPEEDS[speed][:increment_ms] / 1_000
    "⚡ #{speed.capitalize} #{bank_min}+#{increment_sec}"
  end

  # e.g. "Expansions: Nomads (Sword), Harvest" or "Expansions: None"
  def expansions_label
    labels = EXPANSIONS.filter_map do |key, exp|
      next unless expansion?(key)
      # ponytail: only Nomads and Marshlands have options; generalize if another expansion gains one
      case key
      when "nomads" then "#{exp[:label]} (#{options['nomads_sword'] == false ? 'No Sword' : 'Maybe Sword'})"
      when "marshlands" then "#{exp[:label]} (Temple #{(options['temple'] || DEFAULT_OPTIONS['temple']).capitalize})"
      else exp[:label]
      end
    end
    "Expansions: #{labels.presence&.join(', ') || 'None'}"
  end

  # The game-options line shown on the dashboard: expansions, then the chosen decree if any.
  # e.g. "Expansions: Nomads (Maybe Sword) · Decree: Ferry"
  def options_label
    decree_label = (RANDOM_DECREES[options["decree"]] || DECREES[options["decree"]])&.fetch(:label)
    [ expansions_label, decree_label && "Decree: #{decree_label}" ].compact.join(" · ")
  end

  # The dashboard line for a started game: what was actually drawn, not what the table chose.
  def setup_label
    tiles = moves.find_by(action: "populate_boards")&.payload&.fetch("tiles")
    tiles = Array(tiles).map { |t| t["klass"].delete_suffix("Tile").titleize }.uniq
    [
      "Tiles: #{tiles.join(', ')}",
      "Goals: #{Array(goals).map(&:titleize).join(', ')}",
      ("Tasks: #{tasks.map(&:titleize).join(', ')}" if tasks.present?),
      "Decree: #{decree_info&.fetch(:label) || 'None'}"
    ].compact.join(" · ")
  end

  def player_handles
    game_players.map { |gp| gp.player.handle }.join(", ")
  end

  def live_scores
    Scoring.new(self).compute
  end

  # Stable domain query: the hexes where game_player may legally build right
  # now. Delegates to the engine's availability rule; returns coordinate pairs.
  def legal_builds(game_player, terrain: nil)
    terrain ||= game_player.hand_terrains.first
    instantiate
    return [] unless playing?
    board_contents.buildable_cells_for(game_player.order, terrain).sort
  end

  # Stable domain query: the held tiles game_player could activate right now
  # (unused, recognized klass, and permitted in the current turn phase).
  def available_tile_actions(game_player)
    instantiate
    engine = TurnEngine.new(self)
    (game_player.tiles || []).select { |tile| engine.tile_activatable?(tile) }
  end

  # Stable domain query: game_player's current points for one goal or task.
  # Raises KeyError if the goal is not part of this game.
  def score_for(goal, game_player)
    Scoring.new(self).score_for(game_player).fetch(goal.to_s)[:score]
  end

  def complete!
    self.state = "completed"
    self.current_player = nil
    self.scores = Scoring.new(self).compute
    self.mandatory_count = 0
    self.completed_at = Time.current
    transaction do
      save!
      Rating.new(self).apply!
    end
    log_game_results
    Notifier.game_ended(self)
    chat_messages.create!(body: "Game ended.")
    broadcast_game_update
    broadcast_end_game
    broadcast_dashboard_update
  end

  def broadcast_end_game
    broadcast_append_to(
      "game_#{id}",
      target: "game-area",
      partial: "games/end_game_modal",
      locals: { game: self, scores: scores }
    )
  end

  def winners
    return [] unless state == "completed" && scores.present?
    eligible = game_players.reject(&:resigned?)
    return eligible if eligible.length < game_players.length
    max_total = eligible.map { |gp| scores[gp.order.to_s]["total"] }.max
    eligible.select { |gp| scores[gp.order.to_s]["total"] == max_total }
  end

  def instantiate
    # Create objects from the serialized game state
    @board ||= Boards::Board.new(self)
    board_contents.terrain_source = @board
    @board
  end

  # The players' own game lists.
  def broadcast_my_games
    @my_games_stale = false
    game_players.each do |gp|
      user = gp.player
      games = user.my_games.includes(:invited_user, current_player: :player, game_players: :player)
      broadcast_update_to("user_#{user.id}", target: "dashboard-my-games",
        partial: "dashboard/my_games", locals: { games:, viewer: user })
    end
  end

  # Just this game's row in each player's list, which keeps its place.
  def broadcast_my_game_row(engine)
    @my_games_stale = false
    game_players.each do |gp|
      broadcast_replace_to("user_#{gp.user_id}", target: ActionView::RecordIdentifier.dom_id(self, :dashboard_row),
        partial: "dashboard/my_game_row", locals: { game: self, viewer: gp.player, engine: })
    end
  end

  # Every dashboard list, for every user: for when a table opens, fills or goes away, or a game ends.
  def broadcast_dashboard_update
    broadcast_my_games
    User.where(approved: true).each do |user|
      broadcast_update_to("user_#{user.id}", target: "dashboard-waiting-games",
        partial: "dashboard/waiting_games", locals: { games: user.waiting_games, viewer: user })
      broadcast_update_to("user_#{user.id}", target: "dashboard-realtime-games",
        partial: "dashboard/realtime_games", locals: { games: user.realtime_waiting_games, viewer: user })
    end
  end

  # Makes current_player the same object as its entry in game_players, so a change made through
  # one is seen (and saved) through the other.
  def link_current_player!
    association(:current_player).target = game_players.find { |gp| gp.id == current_player_id }
  end

  # What the board partial draws: pieces, the mayor markers, and the active tile (its meeple popups
  # are drawn for the current player). The decree is set at the start only.
  # Anything the partial starts to read must be added here (see BoardBroadcastTest).
  def board_render_key
    [ BoardState.dump(board_contents), current_action["klass"], current_player&.order,
      game_players.map { |gp| gp.supply["mayors"] } ]
  end

  # Set by an action that left what the board shows as it was; the next broadcast then leaves the
  # board alone. Every other broadcast renders it.
  attr_accessor :board_unchanged

  def broadcast_game_update
    skip_board = board_unchanged
    self.board_unchanged = false
    @board = nil # reset the board so we can re-construct it from the game state
    game_players.reload
    ActiveRecord::Associations::Preloader.new(records: game_players.to_a, associations: :player).call
    link_current_player!
    instantiate
    engine = TurnEngine.for_display(self)
    scores = live_scores

    # public stuff
    # - turn state
    broadcast_update_to( # first param is CHANNEL
      "game_#{id}",
      target: "turn-state",
      partial: "games/turn_state",
      locals: { game: self, engine: engine, my_turn: false }
    )
    # - resources
    broadcast_update_to(
      "game_#{id}",
      target: "common-resources",
      partial: "games/common_resources",
      locals: { game: self }
    )
    # - board/map
    broadcast_update_to(
      "game_#{id}",
      target: "board",
      partial: "games/board",
      locals: { game: self }
    ) unless skip_board
    # - Island pull-tab (the decree is drawn when the game starts)
    broadcast_update_to(
      "game_#{id}",
      target: "island-control",
      partial: "games/island_tab",
      locals: { game: self }
    )
    # - game log
    broadcast_update_to(
      "game_#{id}",
      target: "log",
      partial: "games/log",
      locals: { game: self }
    )
    # Each panel exists in two versions: the owner's own, and the masked one everybody else
    # (opponents and observers) sees. Observers get the same HTML, so they add no rendering.
    masked = game_players.to_h { |gp| [ gp.id, render_player_panel(gp, is_me: false, engine:, scores:) ] }

    # private stuff - each player
    game_players.each do |viewer|
      game_players.each do |displayed_player|
        is_me = viewer == displayed_player
        broadcast_update_to(
          "game_player_#{viewer.id}_private", # player's private channel
          target: "game_player_#{displayed_player.id}",
          html: is_me ? render_player_panel(viewer, is_me: true, engine:, scores:) : masked[displayed_player.id]
        )
      end
      broadcast_update_to(
        "game_player_#{viewer.id}_private",
        target: "end-turn-area",
        partial: "games/end_turn",
        locals: { game: self, engine: engine, my_turn: viewer == current_player, my_player: viewer }
      )
    end

    # public per-player panel - lets observers (non-players) see live updates,
    # masked exactly like a fresh page load would mask them (never a real hand,
    # except the current player's, which is publicly displayed per the rules).
    masked.each do |id, html|
      broadcast_update_to("game_player_#{id}", target: "game_player_#{id}", html:)
    end

    # A move within a turn changes no dashboard list; the turn passing or the game starting or ending does.
    case @my_games_stale
    when :list then broadcast_my_games
    when :row then broadcast_my_game_row(engine)
    end
  end

  def capture_snapshot
    {
      "board_contents" => BoardState.dump(board_contents),
      "deck" => deck.dup,
      "discard" => discard.dup,
      "mandatory_count" => mandatory_count,
      "current_action" => current_action.deep_dup,
      "current_player_order" => current_player.order,
      "stone_walls" => stone_walls,
      "interrupts" => interrupts.deep_dup,
      "turn_number" => turn_number,
      "end_trigger_count" => end_trigger_count,
      "move_count" => move_count,
      "players" => game_players.map do |gp|
        { "order" => gp.order, "hand" => gp.hand,
          "supply" => gp.supply.dup, "tiles" => (gp.tiles || []).dup,
          "taken_from" => (gp.taken_from || []).dup,
          "bonus_scores" => gp.bonus_scores.dup }
      end
    }
  end

  # Per-round score totals ({ "0" => 12, ... }), one entry per completed round.
  # Missing ones are derived from move snapshots on first call and stored.
  def score_history
    # Not snapshot_before: it holds a whole board, and this runs on every move.
    round_ends = moves.where(action: "end_turn", game_player: game_players.max_by(&:order)).order(:order)
                      .select(:id, :game_id, :order, :scores_after).to_a
    round_ends.each { |m| m.update_column(:scores_after, totals_after(m)) if m.scores_after.nil? }
    history = round_ends.map(&:scores_after)
    history << scores.transform_values { |s| s["total"] } if state == "completed" && scores.present?
    history
  end

  def restore_snapshot!(snapshot)
    assign_snapshot(snapshot)
    game_players.each(&:save!)
    save!
  end

  # Scores `snapshot` on a throwaway copy of this game; nothing is persisted.
  def scores_at(snapshot)
    copy = Game.find(id)
    copy.assign_snapshot(snapshot)
    Scoring.new(copy).compute
  end

  # Applies a snapshot to this instance and its loaded players, in memory only.
  def assign_snapshot(snapshot)
    self.board_contents = BoardState.load(snapshot["board_contents"])
    self.deck = snapshot["deck"]
    self.discard = snapshot["discard"]
    self.current_action = snapshot["current_action"]
    self.mandatory_count = snapshot["mandatory_count"]
    self.stone_walls = snapshot["stone_walls"]
    self.interrupts = snapshot["interrupts"] || []
    self.turn_number = snapshot["turn_number"]
    self.end_trigger_count = snapshot["end_trigger_count"]
    self.move_count = snapshot["move_count"]
    self.current_player = game_players.find { |gp| gp.order == snapshot["current_player_order"] }

    snapshot["players"].each do |ps|
      gp = game_players.find { |g| g.order == ps["order"] }
      gp.assign_attributes(
        hand: ps["hand"], supply: ps["supply"], tiles: ps["tiles"],
        taken_from: ps["taken_from"], bonus_scores: ps["bonus_scores"]
      )
    end

    @board = nil # force re-instantiation of the read model
  end

  # State after move `m` is the next recorded snapshot, or the live game if none follows.
  def totals_after(m)
    nxt = moves.where(Move.arel_table[:order].gt(m.order)).where.not(snapshot_before: nil).order(:order).first
    result = nxt ? scores_at(nxt.snapshot_before) : live_scores
    result.transform_values { |s| s["total"] }
  end

  SOUND_KEY_FORMAT = /\A[a-z_]+\z/

  # Tell `user`'s open dashboard to jump into this game (a table they opened was joined).
  def broadcast_redirect(user)
    Turbo::StreamsChannel.broadcast_render_to(
      "user_#{user.id}",
      inline: %(<turbo-stream action="redirect" url="#{Rails.application.routes.url_helpers.game_path(self)}"></turbo-stream>)
    )
  end

  def broadcast_sound(key)
    return unless key&.match?(SOUND_KEY_FORMAT)
    Turbo::StreamsChannel.broadcast_render_to(
      "game_#{id}",
      inline: %(<turbo-stream action="play_sound" key="#{key}"></turbo-stream>)
    )
  end

  def board_has_quarry?
    board.map.any? { |s| s.location_hexes.any? { |h| h[:k] == "Quarry" } }
  end

  def next_card
    card = deck.shift
    shuffle_terrain_deck if deck.size < 1
    save
    card
  end

  def shuffle_terrain_deck
    discard_count = discard.size
    self.deck = discard.shuffle
    self.discard.clear
    self.move_count = (move_count || 0) + 1
    moves.build(
      order: move_count,
      action: "shuffle_discards",
      message: "Shuffled #{discard_count} discards into deck",
      deliberate: false,
      reversible: false
    )
    save
  end

  # No mandatory settlement has been built yet this turn. Locking Swamp (possibly via a
  # tile, before the mandatory action) lowers the full count by one without building.
  def mandatory_untouched?(game_player)
    start = game_player.supply["mandatory_start"] || MANDATORY_COUNT + game_player.temple_due
    swamp = turn_phase.chosen_terrain == "B" && start > game_player.temple_due ? 1 : 0
    mandatory_count == start - swamp
  end

  # With no settlements left, the regular mandatory builds can't happen, but Temple pieces
  # still owed must be built.
  def clamp_mandatory_to_supply!(game_player)
    owed = game_player.owed_temple_pieces.size
    return unless game_player.settlements_remaining.zero? && mandatory_count > owed
    self.mandatory_count = owed
  end

  def can_build_mandatory?(game_player)
    mandatory_count.positive? &&
      (game_player.settlements_remaining? || game_player.next_temple_piece(mandatory_count).present?)
  end

  private

  def render_player_panel(player, is_me:, engine:, scores:)
    ApplicationController.render(partial: "games/game_player", formats: [ :html ],
      locals: { game: self, player:, n: is_me ? 0 : 1, is_me:, engine:, scores: })
  end

  def notify_turn
    return unless @turn_passed && !@holding_turn_notice
    @turn_passed = false
    Notifier.your_turn(self) if playing? && current_player
  end

  def log_game_results
    ordered = game_players.order(:order).to_a
    score_line = ordered.map { |gp| "#{gp.player.handle} #{scores[gp.order.to_s]['total']}" }.join(", ")
    rating_line = ordered.map { |gp| "#{gp.player.handle} #{gp.rating_before} → #{gp.rating_after}" }.join(", ")
    self.move_count = (move_count || 0) + 1
    moves.create!(
      order: move_count,
      action: "game_results",
      message: "Scores: #{score_line}. Ratings: #{rating_line}",
      payload: {
        "scores" => scores,
        "ratings" => ordered.map { |gp| { "handle" => gp.player.handle, "rating_before" => gp.rating_before, "rating_after" => gp.rating_after } }
      },
      deliberate: false,
      reversible: false
    )
    save!
  end

  def select_boards(options = {})
    pool = if options[:min_board] || options[:max_board]
      ((options[:min_board] || 0)..(options[:max_board] || Boards::BoardSection::SECTIONS.size - 5)).to_a
    else
      board_pool
    end
    self.boards = pool.sample(4).map { |id| [ id, rand(2) ] }
    required = Array(options[:include_boards]) + (self.options["temple"] == "always" ? [ TEMPLE_BOARD_ID ] : [])
    until required.all? { |b| boards.any? { |bid, _| bid == b } }
      self.boards = pool.sample(4).map { |id| [ id, rand(2) ] }
    end
    self.move_count += 1
    moves.build(
      order: move_count,
      action: "select_boards",
      message: "Boards selected: #{boards.inspect}",
      payload: { "boards" => boards },
      deliberate: false,
      reversible: false
    )
    save
  end

  # The Emperor's Choice: the decree the table chose (options["decree"]) is put in play before any
  # turn, and stays visible to everyone. Unlike `options` (what the table chose), `decree` is what
  # is in play, with whatever was placed for it.
  def select_decree
    self.decree = nil
    name = options["decree"]
    if (random = RANDOM_DECREES[name])
      name = (DECREES.keys.sample if rand(100) < random[:percent])
    end
    return unless DECREES.key?(name) || random # a random draw is logged even when it comes up empty
    self.decree = { "name" => name } if name
    decree["map"] = rand(Boards::Island::SECTIONS.size) if island?
    self.move_count += 1
    moves.build(
      order: move_count,
      action: "select_decree",
      message: "Decree: #{decree_info&.fetch(:label) || "None"}",
      payload: { "decree" => decree },
      deliberate: false,
      reversible: false
    )
    decree["terrain"] = remove_terrain("native_soil_terrain", "Native Soil") if native_soil?
    decree["hex"] = place_volcano if volcano?
    decree["hex"] = place_ferry if ferry?
    place_caves_and_log if caves?
    place_capitols_and_log if capitol?
  end

  # A random Mountain hex of the main map (the Island is not a board section).
  def place_volcano
    instantiate
    BoardState::MAIN_CELLS.select { |r, c| @board.terrain_at(r, c) == "M" }.sample
  end

  # The ferry sits in the middle of the largest body of water (a random one if several tie).
  def place_ferry
    instantiate
    bodies = board_contents.water_bodies
    largest = bodies.map(&:size).max
    body = bodies.select { |b| b.size == largest }.sample
    BoardState.center_of(body)
  end

  CAPITOL_BOARD_IDS = [ 2, 7, 21 ].freeze

  # Each of boards 2, 7 and 21 in play turns one of its Castles into a Capitol; with none of them,
  # one random Castle does. No Castles, no Capitol.
  def place_capitols_and_log
    instantiate
    castles_by_board = @board.map.each_with_index.map do |section, i|
      [ section.id, section.silver_hexes.select { |h| h[:k] == "Castle" }.map { |h| overall_location(i, h[:r], h[:c]) } ]
    end
    chosen = castles_by_board.select { |id, _| CAPITOL_BOARD_IDS.include?(id) }.map { |_, castles| castles.sample }.compact
    chosen = [ castles_by_board.flat_map(&:last).sample ].compact if chosen.empty? && castles_by_board.none? { |id, _| CAPITOL_BOARD_IDS.include?(id) }
    decree["hexes"] = chosen
    @board = nil
    self.move_count += 1
    moves.build(
      order: move_count,
      action: "place_capitols",
      message: "Capitol placed: #{chosen.map { |r, c| "[#{r},#{c}]" }.join(", ").presence || "none"}",
      payload: { "hexes" => chosen },
      deliberate: false,
      reversible: false
    )
  end

  CAVE_MIN_DISTANCE = 3

  def place_caves_and_log
    decree["hexes"] = place_caves
    self.move_count += 1
    moves.build(
      order: move_count,
      action: "place_caves",
      message: "Caves placed: #{decree["hexes"].map { |r, c| "[#{r},#{c}]" }.join(", ").presence || "none"}",
      payload: { "hexes" => decree["hexes"] },
      deliberate: false,
      reversible: false
    )
  end

  # One Cave per quadrant, on the Mountain hex with the most buildable neighbors (random among
  # ties) that is at least CAVE_MIN_DISTANCE from every Silver and Location hex. A quadrant with
  # no such Mountain gets no Cave.
  def place_caves
    instantiate
    special = BoardState::MAIN_CELLS.select { |r, c| %w[S L].include?(@board.terrain_at(r, c)) }
    BoardState::MAIN_CELLS.group_by { |r, c| [ r / 10, c / 10 ] }.values.filter_map do |quadrant|
      candidates = quadrant.select do |cell|
        @board.terrain_at(*cell) == "M" && special.all? { |s| BoardState.distance(cell, s) >= CAVE_MIN_DISTANCE }
      end
      best = candidates.group_by { |cell| board_contents.neighbors(*cell).count { |n| Tiles::Tile::BUILDABLE_TERRAIN.include?(@board.terrain_at(*n)) } }
      best.max_by(&:first)&.last&.sample
    end
  end

  def populate_boards(options = {})
    state = BoardState.new
    instantiate
    placements = []
    @board.map.each_with_index do |board, i|
      board.location_hexes.each do |loc|
        # MVP (and base game) always have 2 tiles per location
        row, col = overall_location(i, loc[:r], loc[:c])
        klass = "#{loc[:k]}Tile"
        state.place_tile(row, col, klass, 2)
        placements << { row:, col:, klass:, qty: 2 }
      end
    end
    nomad_pool = Boards::Board::NOMAD_TILE_POOL.shuffle
    if options[:no_swords] || self.options["nomads_sword"] == false
      nomad_pool.reject! { |t| t.include?("SwordTile") }
    end
    @board.island&.location_hexes&.each do |loc|
      klass = "#{loc[:k]}Tile"
      state.place_tile(loc[:r], loc[:c], klass, 2)
      placements << { row: loc[:r], col: loc[:c], klass:, qty: 2 }
    end
    @board.map.each_with_index do |board_section, i|
      board_section.silver_hexes.select { |h| h[:k] == "Nomad" }.each do |nomad_hex|
        row, col = overall_location(i, nomad_hex[:r], nomad_hex[:c])
        klass = nomad_pool.shift
        next unless klass
        state.place_tile(row, col, klass, 1)
        placements << { row:, col:, klass:, qty: 1 }
      end
    end
    self.board_contents = state
    @board = nil # board was created before tiles were placed; reset so next instantiate is fresh
    Rails.logger.debug("CONTENT AT START: #{self.board_contents}")
    self.move_count = (move_count || 0) + 1
    moves.build(
      order: move_count,
      action: "populate_boards",
      message: "Tiles placed: #{placements.map { |p| "[#{p[:row]},#{p[:col]}] #{p[:klass]} x#{p[:qty]}" }.join(', ')}",
      payload: { "tiles" => placements },
      deliberate: false,
      reversible: false
    )
  end

  def initialize_terrain_deck
    self.discard = terrain_cards
    self.removed_terrain = nil
    shuffle_terrain_deck
  end

  def terrain_cards
    DECK.chars + (any_marshlands_board? ? MARSHLANDS_CARDS : [])
  end

  # Swamp cards only matter if a Marshlands board (with Swamp hexes) is in play.
  def any_marshlands_board?
    Array(boards).any? { |id, _| MARSHLANDS_BOARD_IDS.include?(id) }
  end

  # Scouts: a terrain is taken out of the deck, and the Scouts goal scores next to it.
  def remove_scouts_terrain
    self.removed_terrain = remove_terrain("scouts_terrain", "Scouts")
  end

  # Draw a random terrain still in the deck and take every card offering it (dual cards too) out
  # of the deck, so Scouts and Native Soil never take the same one. Returns the terrain.
  def remove_terrain(action, label)
    terrain = (DECK.chars.uniq & deck.flat_map(&:chars)).sample
    deck.reject! { |card| card.include?(terrain) }
    self.move_count = (move_count || 0) + 1
    moves.build(
      order: move_count,
      action:,
      message: "#{label}: #{Boards::Board::TERRAIN_NAMES[terrain]} cards removed from the deck",
      payload: { "terrain" => terrain },
      deliberate: false,
      reversible: false
    )
    terrain
  end

  OPTIONAL_GOALS = %w[ambassadors citizens discoverers families farmers fishermen hermits knights merchants miners shepherds workers].freeze
  BASE_GOALS = %w[citizens discoverers farmers fishermen hermits knights merchants miners workers].freeze
  NOMAD_GOALS = %w[ambassadors families shepherds].freeze
  MARSHLANDS_GOALS = %w[captains geologists messengers noblewomen scouts vassals].freeze
  HARVEST_GOALS = %w[chainers homesteaders mayors rangers rovers travellers].freeze
  TASKS = %w[advance compass_points fortress home_country place_of_refuge road].freeze
  BASE_BOARD_IDS = (0..7).to_a.freeze
  NOMAD_BOARD_IDS = (8..11).to_a.freeze
  CROSSROADS_BOARD_IDS = (12..15).to_a.freeze
  MARSHLANDS_BOARD_IDS = (16..19).to_a.freeze
  HARVEST_BOARD_IDS = (20..23).to_a.freeze

  def select_goals
    instantiate
    castle_goal = board_has_castles? ? [ "castles" ] : []
    palace_goal = board_has_palaces? ? [ "palaces" ] : []
    capitol_goal = board.silver_hexes_of("Capitol").any? ? [ "capitol" ] : []
    self.goals = capitol_goal + castle_goal + palace_goal + goal_pool.sample(3)
    @board = nil
    self.move_count = (move_count || 0) + 1
    moves.build(
      order: move_count,
      action: "select_goals",
      message: "Goals selected: #{goals.join(', ')}",
      payload: { "goals" => goals },
      deliberate: false,
      reversible: false
    )
    save
  end

  def select_tasks
    crossroads_count = boards.count { |id, _| CROSSROADS_BOARD_IDS.include?(id) }
    self.tasks = TASKS.sample(crossroads_count)
    if tasks.any?
      self.move_count = (move_count || 0) + 1
      moves.build(
        order: move_count,
        action: "select_tasks",
        message: "Tasks selected: #{tasks.join(', ')}",
        payload: { "tasks" => tasks },
        deliberate: false,
        reversible: false
      )
    end
    save
  end

  def goal_pool
    BASE_GOALS +
      (expansion?("nomads") ? NOMAD_GOALS : []) +
      (expansion?("marshlands") ? MARSHLANDS_GOALS : []) +
      (expansion?("harvest") ? HARVEST_GOALS : [])
  end

  def board_pool
    pool = base_board_pool
    case options["temple"]
    when "never" then pool - [ TEMPLE_BOARD_ID ]
    when "always" then pool | [ TEMPLE_BOARD_ID ]
    else pool
    end
  end

  def base_board_pool
    BASE_BOARD_IDS +
      (expansion?("nomads") ? NOMAD_BOARD_IDS : []) +
      (expansion?("crossroads") ? CROSSROADS_BOARD_IDS : []) +
      (expansion?("marshlands") ? MARSHLANDS_BOARD_IDS : []) +
      (expansion?("harvest") ? HARVEST_BOARD_IDS : [])
  end

  def any_harvest_board?
    boards.any? { |id, _| HARVEST_BOARD_IDS.include?(id) }
  end

  def board_has_castles?
    board.silver_hexes_of("Castle").any?
  end

  def board_has_palaces?
    board.map.any? { |s| s.silver_hexes.any? { |h| h[:k] == "Palace" } }
  end

  def start_clocks
    return unless timed?
    bank_ms = SPEEDS.fetch(speed)[:bank_ms]
    game_players.each { |p| p.update(time_remaining_ms: bank_ms) }
    self.turn_started_at = Time.current
  end

  def populate_player_supplies
    game_players.each do |p|
      p.update(supply: { settlements: SETTLEMENTS_PER_PLAYER })
      tiles = [ { "klass" => "MandatoryTile", "used" => true } ]
      tiles << { "klass" => "FarmlandTile", "used" => false } if any_harvest_board?
      decree_tile = DECREE_TILES[decree&.dig("name")]
      tiles << { "klass" => decree_tile, "used" => false } if decree_tile
      p.update(tiles:)
    end
    # save no change to the game object
  end

  def deal_terrain_cards
    game_players.each do |p|
      p.update(hand: [ next_card ])
    end
    save # update the deck
  end

  def choose_start_player
    game_players.shuffle.each_with_index { |p, n| p.update(order: n) }
    update(current_player: first_player)
    self.move_count = (move_count || 0) + 1
    moves.build(
      order: move_count,
      action: "choose_start_player",
      message: "Player order: #{game_players.order(:order).map { |gp| gp.player.handle }.join(', ')}",
      deliberate: false,
      reversible: false
    )
    self.move_count += 1
    moves.build(
      order: move_count,
      action: "turn_start", # system entry: no game_player
      payload: { "hand" => current_player.hand },
      message: current_player.reveal_message,
      deliberate: false,
      reversible: false
    )
  end

  def overall_location(board, row, col)
    [ board / 2 * 10 + row, (board % 2) * 10 + col ]
  end

  def first_player
    game_players.where(order: 0).first
  end
end
