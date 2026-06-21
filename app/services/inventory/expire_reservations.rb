module Inventory
  class ExpireReservations
    def self.call(now: Time.current)
      new(now:).call
    end

    def initialize(now:)
      @now = now
    end

    def call
      expired_count = 0
      errors = []

      reservation_ids.each do |reservation_id|
        outcome = expire(reservation_id)

        if outcome == :expired
          expired_count += 1
        elsif outcome.is_a?(Hash)
          errors << outcome
        end
      end

      metadata = { errors: }

      if errors.empty?
        ApplicationServiceResult.success(data: expired_count, metadata:)
      else
        ApplicationServiceResult.failure(
          error: "expiration_failed",
          data: expired_count,
          metadata:
        )
      end
    end

    private

    attr_reader :now

    def reservation_ids
      Reservation.expired_before(now).pluck(:id)
    end

    def expire(reservation_id)
      Reservation.transaction do
        reservation = Reservation.lock.find_by(id: reservation_id)
        next :skipped unless reservation&.reserved?

        inventory_item = InventoryItem.lock.find_by(
          variant_id: reservation.variant_id,
          location_id: reservation.location_id
        )

        next error(reservation.id, Errors::INVENTORY_STATE_INVALID) unless inventory_item

        inventory_item.release_reserved!(reservation.quantity)
        reservation.mark_expired!
        reservation.audit_logs.create!(
          event: ReservationAuditLog::RESERVATION_EXPIRED,
          previous_status: Reservation::RESERVED,
          new_status: Reservation::EXPIRED,
          message: "Reservation expired",
          metadata: { quantity: reservation.quantity }
        )

        :expired
      rescue ArgumentError
        error(reservation.id, Errors::INVENTORY_STATE_INVALID)
      end
    rescue ActiveRecord::ActiveRecordError => exception
      error(reservation_id, exception.message)
    end

    def error(reservation_id, message)
      { reservation_id:, error: message }
    end
  end
end
