class ExpireReservationsJob < ApplicationJob
  queue_as :default

  def perform
    result = Inventory::ExpireReservations.call(now: Time.current)
    errors = result.metadata[:errors]

    Rails.logger.info("Expired reservations: #{result.data}")
    Rails.logger.error("Reservation expiration errors: #{errors.inspect}") if errors.any?

    result
  end
end
