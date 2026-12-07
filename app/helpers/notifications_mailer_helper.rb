# Mail clients ignore stylesheets, so styles are inline.
module NotificationsMailerHelper
  def email_button(text, url, primary: true)
    colors = primary ? "background:#2f5d3a;color:#ffffff" : "background:#ffffff;color:#2f5d3a"
    link_to text, url, style: "display:inline-block;#{colors};border:2px solid #2f5d3a;border-radius:8px;" \
                              "padding:12px 28px;margin:4px;font-weight:bold;text-decoration:none"
  end

  def email_scores(game, scores)
    rows = game.game_players.sort_by(&:order).map do |gp|
      [ gp.user_id == @user.id ? "You" : gp.player.handle, scores.dig(gp.order.to_s, "total") ]
    end
    tag.table(style: "margin:0 auto 20px;border-collapse:collapse;background:#f4f1e8") do
      safe_join(rows.map { |name, total|
        tag.tr { tag.td(name, style: "padding:6px 16px;text-align:left") + tag.td(total, style: "padding:6px 16px;text-align:right") }
      })
    end
  end

  def score_line(game, scores)
    game.game_players.sort_by(&:order).map { |gp| "#{gp.user_id == @user.id ? "You" : gp.player.handle} #{scores.dig(gp.order.to_s, "total")}" }.join(", ")
  end

  def rating_change(game_player)
    return unless game_player.rating_before && game_player.rating_after
    "Rating #{game_player.rating_before} → #{game_player.rating_after} (#{format("%+d", game_player.rating_after - game_player.rating_before)})"
  end
end
