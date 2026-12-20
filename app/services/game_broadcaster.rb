# Sends a game's pages and dashboards to whoever has them open, as Turbo Streams.
# Reads what the last save and action left on the game (board_unchanged, my_games_stale), so the
# game says what changed and this decides what to draw. The rules never reach in here.
class GameBroadcaster
  SOUND_KEY_FORMAT = /\A[a-z_]+\z/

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
    update("game_#{game.id}", "board", partial: "games/board", locals: { game: }) unless skip_board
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
      update("game_player_#{viewer.id}_private", "end-turn-area", partial: "games/end_turn",
        locals: { game:, view:, my_turn: viewer == game.current_player, my_player: viewer })
    end

    # public per-player panel - lets observers (non-players) see live updates,
    # masked exactly like a fresh page load would mask them (never a real hand,
    # except the current player's, which is publicly displayed per the rules).
    masked.each { |id, html| update("game_player_#{id}", "game_player_#{id}", html:) }

    # A move within a turn changes no dashboard list; the turn passing or the game starting or ending does.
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

  def update(stream, target, **rendering)
    Turbo::StreamsChannel.broadcast_update_to(stream, target:, **rendering)
  end

  def player_panel(player, is_me:, view:, scores:)
    ApplicationController.render(partial: "games/game_player", formats: [ :html ],
      locals: { game: @game, player:, n: is_me ? 0 : 1, is_me:, view:, scores: })
  end
end
