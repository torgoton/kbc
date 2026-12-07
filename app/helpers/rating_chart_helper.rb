# The profile's Rating History: one line, drawn server-side as SVG.
module RatingChartHelper
  WIDTH = 640
  HEIGHT = 280
  LEFT = 62
  RIGHT = 48
  TOP = 14
  BOTTOM = 46
  Y_STEPS = [ 10, 20, 25, 50, 100, 200, 250, 500 ].freeze

  def rating_chart(ratings)
    return tag.p("No rated games yet. Finish a game to start your history.") if ratings.empty?

    low, high = ratings.minmax
    step = Y_STEPS.find { |s| (high - low + 20) / s <= 5 } || Y_STEPS.last
    low = (low - 10).floor.fdiv(step).floor * step
    high = (high + 10).fdiv(step).ceil * step
    plot_width = WIDTH - LEFT - RIGHT
    plot_height = HEIGHT - TOP - BOTTOM
    count = ratings.size
    x = ->(n) { (LEFT + (count == 1 ? plot_width / 2.0 : (n - 1) * plot_width.fdiv(count - 1))).round(1) }
    y = ->(r) { (TOP + (high - r) * plot_height.fdiv(high - low)).round(1) }
    points = ratings.each_with_index.map { |r, i| [ x.(i + 1), y.(r), i + 1, r ] }

    grid = (low..high).step(step).map do |r|
      %(<line class="grid" x1="#{LEFT}" x2="#{WIDTH - RIGHT}" y1="#{y.(r)}" y2="#{y.(r)}"/>) +
        %(<text x="#{LEFT - 8}" y="#{y.(r) + 4}" text-anchor="end">#{r}</text>)
    end
    x_ticks = 1.step(count, [ count.fdiv(10).ceil, 1 ].max).map do |n|
      %(<text class="x-tick" x="#{x.(n)}" y="#{HEIGHT - BOTTOM + 18}" text-anchor="middle">#{n}</text>)
    end
    radius = count > 60 ? 2 : 4
    # ponytail: native <title> tooltips; a crosshair needs JavaScript, add if people ask.
    dots = points.map do |px, py, n, r|
      %(<circle cx="#{px}" cy="#{py}" r="#{radius}"><title>Game #{n}: #{r}</title></circle>)
    end
    last_x, last_y, _, last_rating = points.last

    <<~SVG.html_safe
      <svg class="rating-chart" viewBox="0 0 #{WIDTH} #{HEIGHT}" role="img" aria-label="Rating history: #{count} #{"game".pluralize(count)}, now #{last_rating}">
        #{grid.join}#{x_ticks.join}
        <polyline points="#{points.map { |px, py, | "#{px},#{py}" }.join(" ")}"/>
        #{dots.join}
        <text class="last" x="#{last_x + 8}" y="#{last_y + 4}">#{last_rating}</text>
        <text class="axis-title" x="#{LEFT + plot_width / 2}" y="#{HEIGHT - 6}" text-anchor="middle">Game number</text>
        <text class="axis-title" transform="translate(14 #{TOP + plot_height / 2}) rotate(-90)" text-anchor="middle">Rating</text>
      </svg>
    SVG
  end
end
