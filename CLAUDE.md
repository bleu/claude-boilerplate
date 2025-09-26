# AGENTS.md - Rails Backend Context

This file provides AI assistants with backend-specific conventions for the NovaGestão Rails API.

## Technology Stack

- **Framework**: Ruby on Rails 8.0.2
- **Ruby Version**: 3.4.4
- **Database**: PostgreSQL
- **API**: GraphQL with graphql-ruby gem
- **Authentication**: Devise with JWT tokens
- **Background Jobs**: Solid Queue
- **Caching**: Solid Cache
- **Testing**: RSpec with FactoryBot
- **Code Style**: StandardRB
- **Debugging**: Pry with pry-rails and pry-byebug

## Development Commands

```bash
# Start server
pnpm dev                    # Rails server on port 3000
rails server                # Alternative

# Database
rails db:create            # Create database
rails db:migrate           # Run migrations
rails db:seed              # Seed data
rails db:reset             # Drop, create, migrate, seed

# Testing
bundle exec rspec          # Run all tests
bundle exec rspec spec/models/  # Run specific directory
bundle exec guard          # Watch files and auto-run tests

# Code Quality
bundle exec standardrb     # Check Ruby style
bundle exec standardrb --fix  # Auto-fix style issues
bundle exec brakeman       # Security analysis

# Console
rails console              # Interactive console with Pry
rails c                    # Short version
```

## Rails Conventions

### Model Organization
Models are organized by domain under namespaces:
```ruby
# app/models/accounting/invoice.rb
module Accounting
  class Invoice < ApplicationRecord
    # Associations
    belongs_to :customer, class_name: "Core::Customer"
    has_many :line_items, dependent: :destroy

    # Validations
    validates :number, presence: true, uniqueness: true
    validates :amount, numericality: { greater_than_or_equal_to: 0 }

    # Scopes
    scope :pending, -> { where(status: 'pending') }
    scope :recent, -> { order(created_at: :desc) }

    # Callbacks
    before_validation :generate_number, on: :create

    # Instance methods
    def total
      line_items.sum(:amount)
    end
  end
end
```

### Service Objects
Use service objects for complex business logic:
```ruby
# app/services/accounting/invoice_creator.rb
module Accounting
  class InvoiceCreator
    def initialize(params, user)
      @params = params
      @user = user
    end

    def call
      ActiveRecord::Base.transaction do
        invoice = create_invoice
        create_line_items(invoice)
        send_notification(invoice)
        invoice
      end
    rescue => e
      Rails.logger.error "Invoice creation failed: #{e.message}"
      raise
    end

    private

    def create_invoice
      # Implementation
    end
  end
end
```

### GraphQL Structure

#### Types
```ruby
# app/graphql/types/accounting/invoice_type.rb
module Types
  module Accounting
    class InvoiceType < Types::BaseObject
      field :id, ID, null: false
      field :number, String, null: false
      field :amount, Float, null: false
      field :customer, Types::Core::CustomerType, null: false
      field :line_items, [Types::Accounting::LineItemType], null: false
    end
  end
end
```

#### Resolvers
```ruby
# app/graphql/resolvers/accounting/invoices_resolver.rb
module Resolvers
  module Accounting
    class InvoicesResolver < BaseResolver
      type [Types::Accounting::InvoiceType], null: false

      argument :status, String, required: false
      argument :customer_id, ID, required: false

      def resolve(status: nil, customer_id: nil)
        scope = ::Accounting::Invoice.all
        scope = scope.where(status: status) if status
        scope = scope.where(customer_id: customer_id) if customer_id
        scope.includes(:customer, :line_items)
      end
    end
  end
end
```

#### Mutations
```ruby
# app/graphql/mutations/accounting/create_invoice.rb
module Mutations
  module Accounting
    class CreateInvoice < BaseMutation
      argument :input, Types::Input::InvoiceInput, required: true

      field :invoice, Types::Accounting::InvoiceType, null: true
      field :errors, [String], null: false

      def resolve(input:)
        invoice = ::Accounting::InvoiceCreator.new(
          input.to_h,
          context[:current_user]
        ).call

        {
          invoice: invoice,
          errors: []
        }
      rescue => e
        {
          invoice: nil,
          errors: [e.message]
        }
      end
    end
  end
end
```

## Database Patterns

### Migrations
```ruby
class CreateAccountingInvoices < ActiveRecord::Migration[8.0]
  def change
    create_table :accounting_invoices do |t|
      t.string :number, null: false
      t.decimal :amount, precision: 10, scale: 2, default: 0
      t.references :customer, null: false, foreign_key: { to_table: :core_customers }
      t.string :status, default: 'draft'
      t.timestamps

      t.index :number, unique: true
      t.index :status
      t.index [:customer_id, :status]
    end
  end
end
```

### Database Views
Complex queries use database views:
```sql
-- db/views/v_financial_documents_v01.sql
CREATE OR REPLACE VIEW v_financial_documents AS
SELECT
  id,
  document_type,
  amount,
  due_date,
  status
FROM accounting_invoices
WHERE deleted_at IS NULL;
```

### Database Functions
```sql
-- db/functions/fn_calculate_balance_v01.sql
CREATE OR REPLACE FUNCTION calculate_balance(customer_id bigint)
RETURNS numeric AS $$
BEGIN
  RETURN (
    SELECT COALESCE(SUM(amount), 0)
    FROM accounting_invoices
    WHERE customer_id = $1
  );
END;
$$ LANGUAGE plpgsql;
```

## Testing Patterns

### RSpec Model Tests
```ruby
# spec/models/accounting/invoice_spec.rb
RSpec.describe Accounting::Invoice, type: :model do
  describe 'validations' do
    it { should validate_presence_of(:number) }
    it { should validate_uniqueness_of(:number) }
  end

  describe 'associations' do
    it { should belong_to(:customer) }
    it { should have_many(:line_items) }
  end

  describe '#total' do
    let(:invoice) { create(:accounting_invoice) }

    before do
      create_list(:accounting_line_item, 3, invoice: invoice, amount: 100)
    end

    it 'calculates the sum of line items' do
      expect(invoice.total).to eq(300)
    end
  end
end
```

### Factory Definitions
```ruby
# spec/factories/accounting/invoices.rb
FactoryBot.define do
  factory :accounting_invoice, class: 'Accounting::Invoice' do
    sequence(:number) { |n| "INV-#{n.to_s.rjust(5, '0')}" }
    amount { Faker::Number.decimal(l_digits: 3, r_digits: 2) }
    association :customer, factory: :core_customer
    status { 'draft' }

    trait :pending do
      status { 'pending' }
    end

    trait :with_line_items do
      transient do
        line_items_count { 3 }
      end

      after(:create) do |invoice, evaluator|
        create_list(:accounting_line_item, evaluator.line_items_count, invoice: invoice)
      end
    end
  end
end
```

### GraphQL Testing
```ruby
# spec/graphql/mutations/accounting/create_invoice_spec.rb
RSpec.describe Mutations::Accounting::CreateInvoice, type: :request do
  let(:user) { create(:user) }
  let(:customer) { create(:core_customer) }

  let(:mutation) do
    <<~GQL
      mutation CreateInvoice($input: InvoiceInput!) {
        createInvoice(input: $input) {
          invoice {
            id
            number
            amount
          }
          errors
        }
      }
    GQL
  end

  it 'creates an invoice' do
    variables = {
      input: {
        customerId: customer.id,
        amount: 100.50
      }
    }

    post '/graphql', params: { query: mutation, variables: variables }

    json = JSON.parse(response.body)
    data = json['data']['createInvoice']

    expect(data['errors']).to be_empty
    expect(data['invoice']['amount']).to eq(100.50)
  end
end
```

## Authentication & Authorization

### Current User in GraphQL Context
```ruby
# app/controllers/graphql_controller.rb
class GraphqlController < ApplicationController
  def execute
    context = {
      current_user: current_user,
      request: request
    }

    result = BackendSchema.execute(query, variables: variables, context: context)
    render json: result
  end

  private

  def current_user
    # JWT token decoding logic
  end
end
```

### Authorization in Resolvers
```ruby
def resolve(**args)
  raise GraphQL::ExecutionError, "Not authorized" unless context[:current_user]

  # Resolution logic
end
```

## Performance Optimization

### N+1 Query Prevention
Always use includes for associations:
```ruby
# Bad
Invoice.all.map { |i| i.customer.name }

# Good
Invoice.includes(:customer).map { |i| i.customer.name }
```

### Database Indexes
Add indexes for frequently queried columns:
```ruby
add_index :invoices, [:customer_id, :status]
add_index :invoices, :created_at
```

### Caching
```ruby
class Invoice < ApplicationRecord
  def expensive_calculation
    Rails.cache.fetch("invoice/#{id}/calculation", expires_in: 1.hour) do
      # Expensive operation
    end
  end
end
```

## Error Handling

### Service Object Error Handling
```ruby
class InvoiceService
  class InvoiceError < StandardError; end
  class ValidationError < InvoiceError; end

  def call
    validate_input!
    perform_operation
  rescue ValidationError => e
    Rails.logger.error("Validation failed: #{e.message}")
    raise
  rescue => e
    Rails.logger.error("Unexpected error: #{e.message}")
    Rollbar.error(e) if defined?(Rollbar)
    raise InvoiceError, "Operation failed"
  end
end
```

## Security Best Practices

- Use strong parameters for all controllers
- Validate all inputs at model level
- Use parameterized queries, never string interpolation
- Implement rate limiting for API endpoints
- Use CORS configuration appropriately
- Audit log sensitive operations
- Never log sensitive data (passwords, tokens)
- Use encrypted credentials for secrets

## Code Style Rules

- Follow StandardRB conventions (auto-fixed with `bundle exec standardrb --fix`)
- Use double quotes for strings
- Prefer symbols over strings for hash keys
- Use trailing commas in multi-line arrays/hashes
- Keep methods under 10 lines when possible
- One class per file
- Use descriptive variable names
- Avoid abbreviations

## Common Anti-Patterns to Avoid

- Don't use callbacks for business logic
- Don't put business logic in controllers
- Don't skip database transactions for multi-step operations
- Don't use default_scope
- Don't bypass validations with update_attribute
- Don't use find_by_sql unless absolutely necessary
- Don't create fat models - use service objects
- Don't test implementation, test behavior

## Debugging Tips

```ruby
# Use pry for debugging
binding.pry  # Stops execution and opens console

# Rails console helpers
reload!  # Reload all code
app.get '/path'  # Make HTTP request
helper.number_to_currency(100)  # Test helpers

# Database queries
ActiveRecord::Base.connection.execute("SELECT * FROM users LIMIT 1")
```