class CreateGamePresets < ActiveRecord::Migration[8.1]
  def change
    create_table :game_presets do |t|
      t.string :name, null: false, index: { unique: true }
      t.json :boards
      t.json :goals
      t.json :tasks
      t.timestamps
    end
  end
end
