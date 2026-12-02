module GameRecordsHelper
  LABELS = {
    highest_winning_score: "Highest winning score",
    lowest_winning_score: "Lowest winning score",
    highest_losing_score: "Highest losing score",
    biggest_blowout: "Biggest blowout",
    closest_finish: "Closest finish",
    biggest_upset: "Biggest upset",
    shortest_game: "Shortest game",
    longest_game: "Longest game"
  }.freeze

  DURATIONS = %i[shortest_game longest_game].freeze

  def record_value(key, value)
    DURATIONS.include?(key) ? distance_of_time_in_words(value) : value
  end
end
