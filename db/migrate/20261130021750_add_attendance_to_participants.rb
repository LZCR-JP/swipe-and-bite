class AddAttendanceToParticipants < ActiveRecord::Migration[8.1]
  def change
    add_column :participants, :attendance, :string
    add_column :participants, :attendance_responded_at, :datetime
  end
end
