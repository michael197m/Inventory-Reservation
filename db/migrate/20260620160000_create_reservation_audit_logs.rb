class CreateReservationAuditLogs < ActiveRecord::Migration[8.1]
  def change
    create_table :reservation_audit_logs do |t|
      t.references :reservation, null: false, foreign_key: true
      t.string :event, null: false
      t.string :previous_status
      t.string :new_status, null: false
      t.string :message
      t.jsonb :metadata, default: {}, null: false

      t.timestamps
    end

    add_index :reservation_audit_logs, :event
  end
end
