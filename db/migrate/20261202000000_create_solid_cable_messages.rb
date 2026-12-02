# Production points the cable connection at DATABASE_URL (same DB as primary),
# so Solid Cable's table has to be created by a primary migration.
# Guarded because the dedicated dev cable DB already gets it from db/cable_schema.rb.
class CreateSolidCableMessages < ActiveRecord::Migration[8.1]
  def up
    return if table_exists?(:solid_cable_messages)

    create_table :solid_cable_messages do |t|
      t.binary :channel, limit: 1024, null: false
      t.binary :payload, limit: 536870912, null: false
      t.datetime :created_at, null: false
      t.integer :channel_hash, limit: 8, null: false
      t.index :channel_hash
      t.index :created_at
    end
  end

  def down
    # Intentionally does nothing: the table may predate this migration.
  end
end
