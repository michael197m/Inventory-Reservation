class InventoryItem < ApplicationRecord
  belongs_to :variant
  belongs_to :location

  validates :available_quantity, :reserved_quantity, :committed_quantity,
            numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :variant_id, uniqueness: { scope: :location_id }
  validate :allocations_do_not_exceed_available_quantity

  def remaining_quantity
    available_quantity - reserved_quantity - committed_quantity
  end

  def can_reserve?(quantity)
    valid_quantity?(quantity) && remaining_quantity >= quantity
  end

  def reserve!(quantity)
    validate_reservable_quantity!(quantity)
    update!(reserved_quantity: reserved_quantity + quantity)
  end

  def release_reserved!(quantity)
    validate_reserved_quantity!(quantity)
    update!(reserved_quantity: reserved_quantity - quantity)
  end

  def commit_reserved!(quantity)
    validate_reserved_quantity!(quantity)
    update!(
      reserved_quantity: reserved_quantity - quantity,
      committed_quantity: committed_quantity + quantity
    )
  end

  private

  def valid_quantity?(quantity)
    quantity.is_a?(Integer) && quantity.positive?
  end

  def validate_reservable_quantity!(quantity)
    raise ArgumentError, "quantity cannot be reserved" unless can_reserve?(quantity)
  end

  def validate_reserved_quantity!(quantity)
    return if valid_quantity?(quantity) && reserved_quantity >= quantity

    raise ArgumentError, "reserved quantity cannot be negative"
  end

  def allocations_do_not_exceed_available_quantity
    quantities = [ available_quantity, reserved_quantity, committed_quantity ]
    return unless quantities.all? { |quantity| quantity.is_a?(Numeric) }
    return if available_quantity >= reserved_quantity + committed_quantity

    errors.add(:available_quantity, "must cover reserved and committed quantities")
  end
end
