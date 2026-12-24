# Sends a game's pages and dashboards to whoever has them open, as Turbo Streams.
# Reads what the last save and action left on the game (board_unchanged, my_games_stale), so the
# game says what changed and this decides what to draw. The rules never reach in here.
class GameBroadcaster
  SOUND_KEY_FORMAT = /\A[a-z_]+\z/

  HEX_START = /<div id="(map-cell-\d+-\d+)"/
  DIV_TAG = %r{<div\b|</div>}

  # The board's hexes by id, and the rest of its HTML. A hex runs from its opening div to the div
  # that closes it. Positions are in bytes, as StringScanner counts.
  def self.split_hexes(html)
    scanner = StringScanner.new(html)
    hexes = {}
    rest = +""
    last = 0
    while scanner.skip_until(HEX_START)
      id = scanner[1]
      start = scanner.pos - scanner.matched_size
      depth = 1
      depth += (scanner.matched == "</div>" ? -1 : 1) while depth.positive? && scanner.skip_until(DIV_TAG)
      rest << html.byteslice(last...start)
      hexes[id] = html.byteslice(start...scanner.pos)
      last = scanner.pos
    end
    [ hexes, rest << html.byteslice(last..) ]
  end

  def initialize(game)
    @game = game
  end

  # Redraws the game for everyone looking at it: the public parts on the game's stream, and each
  # player's panels on their own.
  def game_update
    game = @game
    skip_board = game.board_unchanged
    game.board_unchanged = false
    game.board = nil # reset the board so we can re-construct it from the game state
    game.game_players.reload
    ActiveRecord::Associations::Preloader.new(records: game.game_players.to_a, associations: :player).call
    game.link_current_player!
    game.instantiate
    view = GameView.new(game)
    scores = game.live_scores
    players = game.game_players

    # public stuff
    update("game_#{game.id}", "turn-state", partial: "games/turn_state", locals: { game:, view:, my_turn: false })
    update("game_#{game.id}", "common-resources", partial: "games/common_resources", locals: { game: })
    board(full: game.my_games_stale.present?) unless skip_board # the turn passed, or the game started or ended
    # the decree is drawn when the game starts
    update("game_#{game.id}", "island-control", partial: "games/island_tab", locals: { game: })
    update("game_#{game.id}", "log", partial: "games/log", locals: { game: })

    # Each panel exists in two versions: the owner's own, and the masked one everybody else
    # (opponents and observers) sees. Observers get the same HTML, so they add no rendering.
    masked = players.to_h { |gp| [ gp.id, player_panel(gp, is_me: false, view:, scores:) ] }

    # private stuff - each player
    players.each do |viewer|
      players.each do |displayed|
        html = viewer == displayed ? player_panel(viewer, is_me: true, view:, scores:) : masked[displayed.id]
        update("game_player_#{viewer.id}_private", "game_player_#{displayed.id}", html:)
      end
      # Off your turn this area holds Next Game and Claim victory, which change only when the turn passes.
      next unless viewer == game.current_player || game.my_games_stale
      update("game_player_#{viewer.id}_private", "end-turn-area", partial: "games/end_turn",
        locals: { game:, view:, my_turn: viewer == game.current_player, my_player: viewer })
    end

    # public per-player panel - lets observers (non-players) see live updates,
    # masked exactly like a fresh page load would mask them (never a real hand,
    # except the current player's, which is publicly displayed per the rules).
    masked.each { |id, html| update("game_player_#{id}", "game_player_#{id}", html:) }

    # A move within a turn changes no dashboard list; the turn passing or the game starting or ending does.
    next_games if game.my_games_stale
    case game.my_games_stale
    when :list then my_games
    when :row then my_game_row(view)
    end
  end

  def end_game
    Turbo::StreamsChannel.broadcast_append_to("game_#{@game.id}", target: "game-area",
      partial: "games/end_game_modal", locals: { game: @game, scores: @game.scores })
  end

  # The players' own game lists.
  def my_games
    @game.my_games_stale = false
    @game.game_players.each do |gp|
      user = gp.player
      games = user.my_games.includes(:invited_user, current_player: :player, game_players: :player)
      update("user_#{user.id}", "dashboard-my-games", partial: "dashboard/my_games", locals: { games:, viewer: user })
    end
  end

  # Just this game's row in each player's list, which keeps its place.
  def my_game_row(view = GameView.new(@game))
    @game.my_games_stale = false
    @game.game_players.each do |gp|
      Turbo::StreamsChannel.broadcast_replace_to("user_#{gp.user_id}",
        target: ActionView::RecordIdentifier.dom_id(@game, :dashboard_row),
        partial: "dashboard/my_game_row", locals: { game: @game, viewer: gp.player, view: })
    end
  end

  # Each player's Next Game button, on whichever of their other games they have open.
  def next_games
    @game.game_players.each do |gp|
      update("user_#{gp.user_id}_next_game", "next-game", partial: "games/next_game",
        locals: { next_game: Game.next_game_for_user(gp.player) })
    end
  end

  # Every dashboard list, for every user: for when a table opens, fills or goes away, or a game ends.
  def dashboard
    my_games
    User.where(approved: true).each do |user|
      update("user_#{user.id}", "dashboard-waiting-games",
        partial: "dashboard/waiting_games", locals: { games: user.waiting_games, viewer: user })
      update("user_#{user.id}", "dashboard-realtime-games",
        partial: "dashboard/realtime_games", locals: { games: user.realtime_waiting_games, viewer: user })
    end
  end

  # Tell `user`'s open dashboard to jump into this game (a table they opened was joined).
  def redirect(user)
    Turbo::StreamsChannel.broadcast_render_to(
      "user_#{user.id}",
      inline: %(<turbo-stream action="redirect" url="#{Rails.application.routes.url_helpers.game_path(@game)}"></turbo-stream>)
    )
  end

  def sound(key)
    return unless key&.match?(SOUND_KEY_FORMAT)
    Turbo::StreamsChannel.broadcast_render_to(
      "game_#{@game.id}",
      inline: %(<turbo-stream action="play_sound" key="#{key}"></turbo-stream>)
    )
  end

  private

  # The whole board, or, when the last board sent is known, just the hexes whose HTML changed since.
  # What was sent is kept in the cache as digests; without them (a cold cache) the whole board goes out.
  # So it does when anything outside the hexes changed, and when `full`, which repairs a page that
  # missed a message.
  # ponytail: one record of what was sent per game, so two broadcasts of one game racing could leave
  # a hex stale until the next full board; a lock per game if they ever race.
  def board(full:)
    stream = "game_#{@game.id}"
    html = ApplicationController.render(partial: "games/board", formats: [ :html ], locals: { game: @game })
    hexes, rest = self.class.split_hexes(html)
    digests = hexes.transform_values { Digest::MD5.hexdigest(it) }.merge("rest" => Digest::MD5.hexdigest(rest))
    key = "board_digests/#{@game.id}"
    sent = Rails.cache.read(key)

    if full || sent.nil? || sent.keys != digests.keys || sent["rest"] != digests["rest"]
      update(stream, "board", html:)
    elsif (changed = hexes.reject { |id, _| sent[id] == digests[id] }).any?
      Turbo::StreamsChannel.broadcast_stream_to(stream, content: changed.map { |id, hex|
        Turbo::StreamsChannel.turbo_stream_action_tag(:replace, target: id, template: hex)
      }.join)
    end
    Rails.cache.write(key, digests, expires_in: 1.day)
  end

  def update(stream, target, **rendering)
    Turbo::StreamsChannel.broadcast_update_to(stream, target:, **rendering)
  end

  def player_panel(player, is_me:, view:, scores:)
    ApplicationController.render(partial: "games/game_player", formats: [ :html ],
      locals: { game: @game, player:, n: is_me ? 0 : 1, is_me:, view:, scores: })
  end
end
