class Reservation < ApplicationRecord
  RESERVED = "reserved"
  COMMITTED = "committed"
  CANCELLED = "cancelled"
  EXPIRED = "expired"
  STATUSES = [ RESERVED, COMMITTED, CANCELLED, EXPIRED ].freeze

  belongs_to :shop
  belongs_to :variant
  belongs_to :location

  has_many :audit_logs,
           -> { order(created_at: :desc) },
           class_name: "ReservationAuditLog",
           dependent: :destroy,
           inverse_of: :reservation

  scope :reserved, -> { where(status: RESERVED) }
  scope :committed, -> { where(status: COMMITTED) }
  scope :cancelled, -> { where(status: CANCELLED) }
  scope :expired, -> { where(status: EXPIRED) }
  scope :expired_before, ->(time) { reserved.where(expires_at: ..time) }

  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
  validates :status, inclusion: { in: STATUSES }
  validates :idempotency_key, presence: true, uniqueness: { scope: :shop_id }
  validates :expires_at, presence: true, if: :reserved?

  def reserved?
    status == RESERVED
  end

  def committed?
    status == COMMITTED
  end

  def cancelled?
    status == CANCELLED
  end

  def expired?
    status == EXPIRED
  end

  def mark_committed!
    update!(status: COMMITTED)
  end

  def mark_cancelled!
    update!(status: CANCELLED)
  end

  def mark_expired!
    update!(status: EXPIRED)
  end
end
