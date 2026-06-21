namespace :inventory do
  desc "Expire due inventory reservations"
  task expire_reservations: :environment do
    result = Inventory::ExpireReservations.call(now: Time.current)
    errors = result.metadata[:errors]

    puts "Expired reservations: #{result.data}"
    puts "Errors: #{errors.inspect}" if errors.any?
  end
end
