# Throttlebottom - Weather Derivatives Smart Contract

A decentralized platform for weather-based financial instruments built on the Stacks blockchain. Throttlebottom enables hedging against weather risks for agriculture, energy sectors, and other weather-dependent industries through smart contract-based derivatives.

## Overview

Throttlebottom allows users to create and trade weather derivatives that pay out based on actual weather conditions. The platform supports various weather metrics including temperature, rainfall, wind speed, humidity, and solar radiation. Users can take long or short positions on weather events, enabling effective risk management for weather-dependent operations.

## Key Features

### Weather Metrics Support
- Temperature measurements
- Rainfall accumulation
- Wind speed readings
- Humidity levels
- Solar radiation intensity

### Contract Types
- **Call Options**: Pay out when weather values exceed the strike price
- **Put Options**: Pay out when weather values fall below the strike price

### Position Types
- **Long Positions**: Buyers pay a premium upfront and receive payouts if conditions are met
- **Short Positions**: Sellers provide collateral and collect premiums, liable for payouts

### Risk Management
- 150% collateralization requirement for contract creators
- Configurable payout caps to limit maximum exposure
- Protocol-level fee system (default 0.5%)
- Emergency pause functionality for system protection

## How It Works

### Creating a Weather Contract

Contract creators specify:
- Weather metric type (temperature, rainfall, etc.)
- Geographic location identifier
- Strike value (threshold for payout)
- Contract type (call or put)
- Premium amount per unit
- Maximum payout cap
- Contract duration (1 day to 1 year)
- Collateral amount (minimum 150% of payout cap)

### Opening Positions

**Long Position (Buyer)**:
- Pay premium + protocol fee
- Receive payout if weather conditions meet contract terms
- No collateral required
- Limited risk to premium paid

**Short Position (Seller)**:
- Lock collateral (150% of potential payout)
- Collect premium from buyers
- Liable for payouts if conditions are met
- Excess collateral returned after settlement

### Settlement Process

1. Contract expires after specified duration
2. Authorized oracle submits verified weather data
3. Oracle settles contract with final weather value
4. Position holders claim payouts based on settlement
5. Unused collateral returned to short position holders

## Contract Architecture

### Core Components

**Administrative Controls**:
- Oracle management (add/remove authorized data providers)
- Protocol fee configuration (max 5%)
- Emergency pause/resume functionality
- Treasury address management

**Contract Creation**:
- Parameterized weather derivative generation
- Automatic collateral locking
- Duration validation (1-365 days)
- Strike value limits (0-1,000,000)

**Position Management**:
- Long and short position opening
- Position tracking per user and contract
- Automatic premium and fee collection
- Collateral requirement calculation

**Oracle System**:
- Multiple authorized oracles
- Weather data submission and verification
- Settlement validation
- Timestamp recording

**Settlement & Payouts**:
- Automatic payout calculation
- Position-based settlement
- Collateral return mechanism
- Single-claim enforcement

## Usage Examples

### For Agricultural Producers

A farmer expects rainfall of at least 50mm during the growing season. They buy a put option with a strike of 50mm. If rainfall falls below 50mm, they receive a payout to offset crop losses.

### For Energy Companies

A solar energy company needs protection against cloudy weather. They buy a call option on solar radiation. If radiation exceeds normal levels, they profit; if it's below, the payout helps offset lost revenue.

### For Risk Managers

Institutional investors can take short positions to collect premiums, acting as insurance providers for weather-related risks while earning yield on their collateral.

## Security Features

### Access Control
- Owner-only administrative functions
- Oracle authorization system
- Position holder verification
- Contract creator tracking

### Financial Safeguards
- Over-collateralization requirements
- Payout cap limits
- Protocol fee collection
- Collateral lock mechanisms

### Contract Validation
- Duration bounds checking
- Strike value limits
- Metric type verification
- Expiry enforcement

### Settlement Protection
- Single settlement per contract
- Oracle verification requirements
- Data consistency checks
- Position activation status

## Technical Specifications

### Constants
- Minimum contract duration: 144 blocks (~1 day)
- Maximum contract duration: 52,560 blocks (~1 year)
- Collateralization ratio: 150%
- Basis points: 10,000
- Default protocol fee: 50 basis points (0.5%)
- Maximum protocol fee: 500 basis points (5%)

### Data Structures

**Weather Contracts**: Store complete contract parameters, settlement status, and position totals

**Positions**: Track individual user positions with size, premiums, and collateral

**User Positions**: Map users to their positions per contract (max 100 positions)

**Weather Data**: Store oracle submissions with values, timestamps, and verification status

### Functions

**Administrative**: add-oracle, remove-oracle, set-protocol-fee, pause-contract, resume-contract, set-treasury

**Core Operations**: create-weather-contract, open-long-position, open-short-position

**Oracle Functions**: submit-weather-data, settle-contract

**Settlement**: claim-payout

**Read-Only**: get-contract, get-position, get-user-positions, get-weather-data, calculate-potential-payout, is-contract-expired, get-current-block

## Use Cases

### Agriculture
- Crop insurance against drought or excessive rain
- Temperature protection for frost-sensitive crops
- Growing season weather risk management

### Energy
- Solar farm protection against cloudy periods
- Wind farm hedging for calm weather
- Heating/cooling demand prediction

### Event Planning
- Outdoor event weather insurance
- Tourism industry protection
- Construction project risk management

### Financial Services
- Weather-linked structured products
- Portfolio diversification
- Alternative investment strategies

## Economic Model

### For Long Position Holders
- Pay premium upfront
- Receive leveraged exposure to weather events
- Limited downside (premium paid)
- Unlimited upside (up to payout cap)

### For Short Position Holders
- Earn premiums from buyers
- Provide liquidity to market
- Yield on locked collateral
- Risk managed through collateral requirements

### For the Protocol
- Collect fees on premium payments
- Sustainable revenue model
- Treasury accumulation for development
- Incentive alignment with users

## Governance

The contract owner maintains administrative control over:
- Oracle authorization and removal
- Protocol fee adjustments (capped at 5%)
- Emergency pause capabilities
- Treasury address updates

Future versions may implement decentralized governance mechanisms for community-driven protocol management.

## Oracle Integration

Authorized oracles are responsible for:
- Monitoring weather conditions at specified locations
- Submitting verified data after contract expiry
- Ensuring data accuracy and timeliness
- Maintaining reputation through consistent performance

The multi-oracle design allows for data redundancy and verification, enhancing the reliability of settlement values.

## Smart Contract Design

Built on Clarity, the smart contract language for Stacks, Throttlebottom benefits from:
- Decidability: No recursion means guaranteed termination
- Transparent execution: All code visible on-chain
- Bitcoin finality: Settled on Bitcoin blockchain
- Type safety: Compile-time error detection

## Development Status

Current version includes:
- Complete contract creation and position management
- Oracle data submission and settlement
- Collateral and premium handling
- Fee collection mechanism
- Administrative controls
