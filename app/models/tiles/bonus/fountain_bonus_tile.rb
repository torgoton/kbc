module Tiles
  class Bonus
    class FountainBonusTile < Tiles::Bonus
      def activation = :passive
      CREATOR = "Claude (placeholder icon)".freeze
      DESCRIPTION = "Your Fountain tile can also build on Mountain.".freeze
    end
  end
end
