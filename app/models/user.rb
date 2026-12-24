# == Schema Information
#
# Table name: users
#
#  id                :bigint           not null, primary key
#  admin             :boolean          default(FALSE), not null
#  approved          :boolean          default(FALSE)
#  dashboard_seen_at :datetime
#  email_address     :string           not null
#  handle            :string           not null
#  last_seen_at      :datetime
#  password_digest   :string           not null
#  preferences       :jsonb            not null
#  rating            :integer          default(1500), not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#
# Indexes
#
#  index_users_on_email_address  (email_address) UNIQUE
#  index_users_on_handle         (handle) UNIQUE
#
class User < ApplicationRecord
  has_secure_password
  has_many :sessions, dependent: :destroy
  has_many :push_subscriptions, through: :sessions, source: :push_subscription
  has_many :presences, dependent: :delete_all

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  has_many :game_players
  has_many :games, through: :game_players

  validates :email_address, presence: true
  validates :handle, presence: true, uniqueness: true
  validates :password, presence: true, on: :create

  # Settings live in the preferences jsonb; a missing key means the default.
  scope :invitable, -> { where(approved: true).where("preferences->>'allow_invites' IS DISTINCT FROM 'false'") }

  def allow_invites? = preferences["allow_invites"] != false
  def appear_offline? = preferences["appear_offline"] == true
  def animate_moves? = preferences["animate_moves"] != false

  CONFIRM_END_TURN = { "never" => "Never", "unspent" => "Only with unspent tiles", "always" => "Always" }.freeze

  # true/false are what the old checkbox saved.
  def confirm_end_turn
    case (saved = preferences["confirm_end_turn"])
    when true then "always"
    when false then "never"
    else saved || "unspent"
    end
  end


  def email?(event) = preferences.fetch("email_events", []).include?(event)

  def game_defaults
    { "speed" => "", "decree" => "sometimes" }
      .merge(Game::DEFAULT_OPTIONS)
      .merge(preferences.fetch("game_defaults", {}))
  end

  def my_games
    games.where(state: [ "playing", "waiting" ]).order(realtime: :desc, created_at: :asc, id: :asc)
  end

  # Open tables I could join (not real time), skipping ones reserved for someone else.
  def waiting_games
    open_tables.where(realtime: false)
  end

  # Open real-time tables I could join right now: the creator must be on the
  # dashboard and not already busy in a playing real-time game (that hides
  # their other tables until it ends).
  def realtime_waiting_games
    open_tables.where(realtime: true).select { |game| game.joinable_by?(self) }
  end

  def in_realtime_game?
    games.playing.where(realtime: true).exists?
  end

  REALTIME_TABLE_LIMIT = 3

  # Unstarted real-time tables never expire, so cap how many one user can hold.
  def realtime_table_limit_reached?
    games.waiting.where(realtime: true).count >= REALTIME_TABLE_LIMIT
  end

  def on_dashboard?
    Presence.online?(id, "dashboard")
  end

  def completed_games
    games.completed.order(updated_at: :desc, id: :desc)
  end

  def games_won_count
    completed_games.includes(game_players: :player).count { |game| game.winners.any? { |gp| gp.user_id == id } }
  end

  def win_percentage
    total = completed_games.count
    total.zero? ? 0 : (100.0 * games_won_count / total).round
  end

  def peak_rating
    [ rating, game_players.maximum(:rating_after) ].compact.max
  end

  # Mean own score over completed games, skipping ones I resigned.
  def average_score
    totals = game_players.where(resigned_at: nil).joins(:game).merge(Game.completed)
      .filter_map { |gp| gp.game.scores&.dig(gp.order.to_s, "total") }
    (totals.sum.to_f / totals.size).round(1) if totals.any?
  end

  # Results of my last games, newest first, e.g. "WWLWL".
  def recent_form(count = 5)
    completed_games.includes(:game_players).first(count).map { |game| game.winners.any? { |gp| gp.user_id == id } ? "W" : "L" }.join
  end

  # My rating after each rated game, oldest first.
  def rating_history
    game_players.where.not(rating_after: nil).joins(:game)
      .order(Arel.sql("COALESCE(games.completed_at, games.updated_at), games.id"))
      .pluck(:rating_after)
  end

  def rated_games_count
    game_players.where.not(rating_after: nil).count
  end

  # What others are shown. Delivery decisions use Presence.online? directly.
  def online?
    !appear_offline? && Presence.online?(id, "site")
  end

  private

  def open_tables
    Game.waiting.where(invited_user_id: [ nil, id ])
      .where.not(id: game_players.select(:game_id))
      .includes(game_players: :player)
      .order(created_at: :asc, id: :asc)
  end
end
