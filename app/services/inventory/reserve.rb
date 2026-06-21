module Inventory
  class Reserve
    def self.call(shop_id:, variant_id:, location_id:, quantity:, idempotency_key:)
      new(
        shop_id:,
        variant_id:,
        location_id:,
        quantity:,
        idempotency_key:
      ).call
    end

    def initialize(shop_id:, variant_id:, location_id:, quantity:, idempotency_key:)
      @shop_id = shop_id
      @variant_id = variant_id
      @location_id = location_id
      @quantity = quantity
      @idempotency_key = idempotency_key
    end

    def call
      return failure(Errors::INVALID_QUANTITY) unless quantity.is_a?(Integer) && quantity.positive?
      return failure(Errors::IDEMPOTENCY_KEY_REQUIRED) if idempotency_key.blank?

      existing_reservation = find_existing_reservation
      return success(existing_reservation) if existing_reservation

      reserve_inventory
    rescue ActiveRecord::RecordNotFound
      failure(Errors::INVENTORY_NOT_FOUND)
    rescue ActiveRecord::RecordNotUnique
      success(find_existing_reservation!)
    end

    private

    attr_reader :shop_id, :variant_id, :location_id, :quantity, :idempotency_key

    def reserve_inventory
      InventoryItem.transaction do
        inventory_item = InventoryItem.lock.find_by!(
          variant_id:,
          location_id:
        )

        return failure(Errors::INSUFFICIENT_INVENTORY) unless inventory_item.can_reserve?(quantity)

        inventory_item.reserve!(quantity)

        reservation = Reservation.create!(
          shop_id:,
          variant_id:,
          location_id:,
          quantity:,
          status: Reservation::RESERVED,
          idempotency_key:,
          expires_at: 15.minutes.from_now
        )
        reservation.audit_logs.create!(
          event: ReservationAuditLog::RESERVATION_CREATED,
          previous_status: nil,
          new_status: Reservation::RESERVED,
          message: "Reservation created",
          metadata: {
            quantity:,
            variant_id:,
            location_id:
          }
        )

        success(reservation)
      end
    end

    def find_existing_reservation
      Reservation.find_by(shop_id:, idempotency_key:)
    end

    def find_existing_reservation!
      Reservation.find_by!(shop_id:, idempotency_key:)
    end

    def success(reservation)
      ApplicationServiceResult.success(data: reservation)
    end

    def failure(error)
      ApplicationServiceResult.failure(error:)
    end
  end
end
