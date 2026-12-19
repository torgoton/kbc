module Tiles
  class Bonus
    class TempleBonusTile < Tiles::Bonus
      def activation = :passive
      CREATOR = "Claude (placeholder icon)".freeze
      DESCRIPTION = "The first settlement of your mandatory action has no adjacency requirement.".freeze
    end
  end
end
