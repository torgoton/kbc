class StatisticsController < ApplicationController
  TOP_PLAYERS = 5

  def index
    @top_players = User.where(approved: true).order(rating: :desc, id: :asc).limit(TOP_PLAYERS)
    @records = GameRecords.new.records
  end
end
