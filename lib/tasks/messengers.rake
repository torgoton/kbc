namespace :messengers do
  desc "Rescore Messengers in completed games, then replay all ratings in order. Dry run unless APPLY=1"
  task rescore: :environment do
    apply = ENV["APPLY"] == "1"
    rated = Game.where(state: "completed", id: GamePlayer.where.not(rating_after: nil).select(:game_id)).order(:completed_at, :id).to_a
    before = User.pluck(:id, :handle, :rating).to_h { |id, h, r| [ id, [ h, r ] ] }

    ActiveRecord::Base.transaction do
      # Rating deltas chain (K depends on prior games), so reset and replay every rated game.
      GamePlayer.update_all(rating_before: nil, rating_after: nil)
      User.update_all(rating: Rating::CONFIG[:start])

      rated.each do |game|
        game.reload
        if Array(game.goals).include?("messengers")
          goal = Scoring::Goals::Messengers.new(game.tap(&:instantiate))
          scores = game.scores.deep_dup
          game.game_players.each do |gp|
            s = scores[gp.order.to_s]
            new = goal.score_for(gp)[:score]
            old = s.dig("messengers", "score")
            next if new == old
            s["messengers"] = { "score" => new }
            s["total"] += new - old
            puts "game #{game.id} P#{gp.order} messengers #{old} -> #{new}, total #{s['total']}"
          end
          game.update!(scores: scores)
        end
        Rating.new(game).apply!
      end

      puts "Rating changes:"
      User.where(id: before.keys).each do |u|
        h, old = before[u.id]
        puts "  #{h}: #{old} -> #{u.rating}" if u.rating != old
      end
      raise ActiveRecord::Rollback unless apply
    end
    puts apply ? "APPLIED" : "Dry run, rolled back. Re-run with APPLY=1."
  end
end
