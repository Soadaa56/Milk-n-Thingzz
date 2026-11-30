class Craft < ApplicationRecord
  has_many :variants, dependent: :destroy
  has_many :images, through: :variants

  attribute :for_sale, :boolean, default: true

  accepts_nested_attributes_for :variants, allow_destroy: true

  before_validation :generate_slug
  before_validation :normalize_name

  validates :name, presence: true
  validates :slug, presence: true, uniqueness: { message: "Name is already taken" }
  validates :default_price,
    numericality: { 
      greater_than: 0,
      message: ": Must have a price if marked for sale" 
      }, if: :for_sale?

  def cover_image
    images.first
  end

  private

  def generate_slug
    self.slug = name.parameterize
  end

  def normalize_name
    self.name = name.squish if name.present?
  end
end