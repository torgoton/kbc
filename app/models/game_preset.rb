# == Schema Information
#
# Table name: game_presets
#
#  id         :bigint           not null, primary key
#  boards     :json
#  goals      :json
#  name       :string           not null
#  tasks      :json
#  created_at :datetime         not null
#  updated_at :datetime         not null
#
# Indexes
#
#  index_game_presets_on_name  (name) UNIQUE
#

# A named setup offered on the New Game form. Added by hand, see README.
class GamePreset < ApplicationRecord
  PARTS = %w[boards goals tasks].freeze

  validates :name, presence: true, uniqueness: true, exclusion: { in: ->(_) { %w[Custom custom Random random] } }
  validate :parts_are_usable

  # Cleaned, so that even a row written straight into the database can't break a game's start.
  def setup = GameSetup.clean(name:, boards:, goals:, tasks:)

  private

  def parts_are_usable
    PARTS.each do |part|
      given = self[part]
      next if given.nil?
      kept = setup[part]
      same = given.is_a?(Array) && kept.first(given.size) == given
      errors.add(part, "has an unknown, repeated or extra entry") unless same
    end
  end
end
