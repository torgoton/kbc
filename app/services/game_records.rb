# Exceptional completed games. Games with a resignation are skipped: their
# scores aren't a fair contest.
class GameRecords
  def records
    stats = games.filter_map { |game| stats_for(game) }
    {
      highest_winning_score: best(stats, :max) { |s| s[:winning] },
      lowest_winning_score: best(stats, :min) { |s| s[:winning] },
      highest_losing_score: best(stats.select { |s| s[:losing] }, :max) { |s| s[:losing] },
      biggest_blowout: best(stats, :max) { |s| s[:margin] },
      closest_finish: best(stats, :min) { |s| s[:margin] },
      biggest_upset: best(stats.select { |s| s[:upset] }, :max) { |s| s[:upset] },
      shortest_game: best(stats.select { |s| s[:duration] }, :min) { |s| s[:duration] },
      longest_game: best(stats.select { |s| s[:duration] }, :max) { |s| s[:duration] }
    }
  end

  private

  def games
    Game.completed.where.not(scores: nil).includes(:game_players)
      .reject { |game| game.game_players.any?(&:resigned?) }
  end

  def stats_for(game)
    totals = game.game_players.map { |gp| game.scores.dig(gp.order.to_s, "total") }.compact.sort.reverse
    return if totals.size < 2
    { game: game, winning: totals[0], losing: totals.find { |t| t < totals[0] }, margin: totals[0] - totals[1],
      upset: upset_gap(game), duration: durations[game.id] }
  end

  # Rating points the sole winner gave away to the best-rated opponent.
  def upset_gap(game)
    winners = game.winners
    return unless winners.one?
    others = game.game_players - winners
    ratings = (winners + others).map(&:rating_before)
    return if ratings.any?(&:nil?)
    gap = others.map(&:rating_before).max - winners.first.rating_before
    gap if gap.positive?
  end

  # Seconds between a game's first and last deliberate move (nil with fewer than two).
  def durations
    @durations ||= Move.where(deliberate: true).group(:game_id).pluck(:game_id, "MIN(created_at)", "MAX(created_at)")
      .to_h { |id, first, last| [ id, (last - first).to_i ] }
      .select { |_, seconds| seconds.positive? }
  end

  def best(stats, how)
    pick = stats.public_send(:"#{how}_by") { |s| yield s }
    pick && { game: pick[:game], value: yield(pick) }
  end
end
