  class User < ApplicationRecord
    pay_customer default_payment_processor: :stripe, stripe_attributes: :stripe_attributes
    # Include default devise modules. Others available are:
    # :confirmable, :lockable, :timeoutable, :trackable and :omniauthable
    devise :database_authenticatable, :registerable,
          :recoverable, :rememberable, :validatable
          # :registerable (disable sign-ups until stmp ses setup)
          
    enum :role, { standard: 0, admin: 1 }

    has_one :cart
    has_many :cart_items, through: :cart
    has_many :orders

    before_validation :set_default_role

    
    private
    
    def set_default_role
      self.role ||= :standard
    end
    
    def stripe_attributes(pay_customer)
      {
        metadata: {
          pay_customer_id: pay_customer.id,
          user_id: id || pay_customer.owner_id
        }
      }
    end
  end
