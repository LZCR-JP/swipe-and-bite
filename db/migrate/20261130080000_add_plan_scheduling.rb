class AddPlanScheduling < ActiveRecord::Migration[8.1]
  def change
    add_column :nomikais, :time_mode, :string
    add_column :nomikais, :start_time, :string
    add_column :participants, :available_times, :jsonb, default: [], null: false
    add_column :participants, :time_vote_submitted_at, :datetime
  end
end
