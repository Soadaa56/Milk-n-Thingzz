class CheckoutsController < ApplicationController
  before_action :set_cart
  before_action :verify_cart

  def new
    @cart_items = @cart.cart_items.includes(variant: [:craft, :images])  
  end

  # Assume stripe checkout for now; could refactor for google pay later
  def create
    unless current_user.payment_processor.processor_id
      @customer = Stripe::Customer.create({
        email: current_user.email
      })
    end

    @order = Order.createOrderFromCart!(@cart)
    @cart_items = @cart.cart_items.map do |item|
      product = Variant.find(item[:variant_id])
      {
        price_data: {
          currency: "usd",
          unit_amount: (product.price * 100).to_i,
          product_data: {
            name: product.craft.name,
            description: product.name,
          }
        },
        quantity: item[:quantity]
      }
    end

    session = Stripe::Checkout::Session.create(checkout_options)
    @order.update!(stripe_checkout_session_id: session.id)

    Rails.logger.info(session)

    redirect_to session.url, allow_other_host: true
  rescue Stripe::StripeError => e
    redirect_to new_checkout_path, alert: e.message
  end

  private

  def checkout_disabled
    redirect_to new_checkout_path, alert: "Checkout is disabled currently"
  end

  def set_cart
    @cart = current_cart
  end

  def verify_cart
    cart_items_adjusted = false

    @cart.cart_items.each do |item|
      variant = item.variant

      unless variant.for_sale? && variant.in_stock? && variant.craft.active?
        item.destroy
        cart_items_adjusted = true
        next
      end

      # Assumes stock is > 0 due to above check
      unless variant.stock >= item.quantity
        item.update!(quantity: variant.stock)
        cart_items_adjusted = true
      end
    end

    if cart_items_adjusted
      redirect_to new_checkout_path, notice: "Cart adjusted due to stock mismatch!"
    end
  end

  def checkout_options
    options = {
        success_url: root_url(success: true),
        cancel_url: new_checkout_url,
        line_items: @cart_items,
        mode: "payment",
        currency: "usd",

        ui_mode: "hosted_page",
        allow_promotion_codes: false,
        submit_type: "auto",
        integration_identifier: "hosted_web_0001",
        origin_context: "web",
  
        excluded_payment_method_types: [
          # Disable all just in case I open up international payments in the future
          "us_bank_account",  # ACH Direct Debit
          "sepa_debit",       # SEPA Direct Debit
          "au_becs_debit",    # BECS Direct Debit (Australia)
          "acss_debit",       # Pre-authorized debit (Canada)
          "bacs_debit",       # Bacs Direct Debit (UK)
        ],  
        
        automatic_tax: { enabled: true },

        customer_update: {},
        
        shipping_address_collection: {
          allowed_countries: ["US"]
        },
        
        billing_address_collection: "required",
        shipping_options: [
          shipping_rate_data: {
            type: "fixed_amount",
            fixed_amount: { amount: 700, currency: "usd" },
            display_name: "Standard Shipping (5-10 business days)",
            tax_behavior: "exclusive"
          }
        ],
  
        metadata: {
          cart_id: @cart.id.to_s,
          order_id: @order.id
        }
      }

    if current_user
      options[:customer] = current_user.payment_processor.processor_id || @customer.id
      options[:client_reference_id] = current_user.id.to_s
      options[:metadata][:user_id] = current_user.id.to_s
      options[:customer_update][:address] = "auto"
      options[:customer_update][:shipping] = "auto"
      options[:customer_update][:name] = "auto"
    else
      options[:customer_creation] = "always"
    end

    options
  end
end