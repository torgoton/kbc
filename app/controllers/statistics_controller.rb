class StatisticsController < ApplicationController
  TOP_PLAYERS = 5

  def index
    @top_players = User.where(approved: true, id: established_user_ids)
      .order(rating: :desc, id: :asc).limit(TOP_PLAYERS)
    @records = GameRecords.new.records
  end

  private

  # Users past the provisional threshold (same rule as User#rated_games_count).
  def established_user_ids
    GamePlayer.where.not(rating_after: nil).group(:user_id)
      .having("COUNT(*) >= ?", Rating::CONFIG[:provisional_games]).select(:user_id)
  end
end
