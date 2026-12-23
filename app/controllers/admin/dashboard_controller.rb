class Admin::DashboardController < Admin::BaseController
  STALLED_AFTER = 3.days
  # Recorded as deliberate, but setting up a table is not a move.
  LOBBY_ACTIONS = %w[open_table game_options join_table].freeze

  def index
    @announcements = Announcement.order(created_at: :desc).limit(2)
    @users = User.order(created_at: :desc, id: :desc)
    @pending_users = User.where(approved: [ false, nil ]).count
    @failed_jobs = SolidQueue::FailedExecution.count

    playing = Game.where(state: "playing")
    @games_in_progress = playing.count
    active = Move.where(deliberate: true).or(Move.where(action: "start_game"))
                 .where(created_at: STALLED_AFTER.ago..)
    @stalled_game_ids = playing.where.not(id: active.select(:game_id)).order(:id).ids

    player_moves = Move.where(deliberate: true).where.not(action: LOBBY_ACTIONS)
    @last_move = player_moves.includes(game_player: :player).order(updated_at: :desc).first
    @moves_per_day = daily_counts(player_moves)
  end

  private
    # Days are UTC, and include the empty ones.
    def daily_counts(moves)
      counts = moves.group("DATE(created_at)").count
      return {} if counts.empty?

      (counts.keys.min..Date.current).index_with { |day| counts.fetch(day, 0) }
    end
end
