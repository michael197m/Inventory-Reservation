class CreateInventoryReservationDomain < ActiveRecord::Migration[8.1]
  def change
    create_table :shops do |t|
      t.string :name

      t.timestamps
    end

    create_table :products do |t|
      t.references :shop, null: false, foreign_key: true
      t.string :name

      t.timestamps
    end

    create_table :variants do |t|
      t.references :product, null: false, foreign_key: true
      t.string :sku
      t.string :name

      t.timestamps
    end
    add_index :variants, [ :product_id, :sku ], unique: true

    create_table :locations do |t|
      t.string :name

      t.timestamps
    end

    create_table :inventory_items do |t|
      t.references :variant, null: false, foreign_key: true
      t.references :location, null: false, foreign_key: true
      t.integer :available_quantity, default: 0, null: false
      t.integer :reserved_quantity, default: 0, null: false
      t.integer :committed_quantity, default: 0, null: false

      t.timestamps
    end
    add_index :inventory_items, [ :variant_id, :location_id ], unique: true

    create_table :reservations do |t|
      t.references :shop, null: false, foreign_key: true
      t.references :variant, null: false, foreign_key: true
      t.references :location, null: false, foreign_key: true
      t.integer :quantity, null: false
      t.string :status, null: false
      t.string :idempotency_key, null: false
      t.datetime :expires_at

      t.timestamps
    end
    add_index :reservations, [ :shop_id, :idempotency_key ], unique: true
    add_index :reservations, :status
    add_index :reservations, :expires_at
  end
end
