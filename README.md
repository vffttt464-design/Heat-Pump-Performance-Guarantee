# Heat-Pump-Performance-Guarantee

## Overview

A decentralized warranty-as-a-service platform built on Stacks blockchain that provides performance guarantees for heat pump installations. The system ties warranty payouts to measured Coefficient of Performance (COP) and seasonal energy savings, creating transparent and automated performance-based warranties.

## Problem Statement

Traditional heat pump warranties often fail to account for real-world performance degradation. Homeowners invest in energy-efficient systems expecting specific savings, but have limited recourse when systems underperform. Installers lack mechanisms to confidently guarantee performance, and manufacturers struggle with costly warranty claims that don't reflect actual usage patterns.

## Solution

This smart contract system provides:

- **Automated Performance Monitoring**: Real-time COP/SCOP metering with weather normalization
- **Transparent Baseline Modeling**: Counterfactual energy load inference using pre/post retrofit data
- **Fair Payout Mechanisms**: Tiered payouts for underperformance with installer backstop protection
- **Trustless Execution**: Blockchain-based automation eliminates disputes and manual claims processing

## System Architecture

### Smart Contracts

#### 1. COP Oracle Contract (`cop-oracle.clar`)
Handles onboard sensor fusion for COP (Coefficient of Performance) and SCOP (Seasonal Coefficient of Performance) metering with weather normalization.

**Key Features:**
- Submit and store COP readings with timestamps
- Weather data integration for normalized performance calculations
- Historical performance tracking
- Data validation and authenticity checks

#### 2. Baseline Model Contract (`baseline-model.clar`)
Manages counterfactual load inference using pre-installation and post-installation retrofit data.

**Key Features:**
- Store pre-retrofit energy consumption baselines
- Track post-retrofit actual consumption
- Calculate expected vs. actual savings
- Historical comparison analytics

#### 3. Guarantee Payout Contract (`guarantee-payout.clar`)
Implements tiered payout structure for underperformance scenarios with installer backstop mechanisms.

**Key Features:**
- Multi-tier payout thresholds based on performance deviation
- Escrow management for warranty funds
- Automated payout calculations
- Installer liability protection mechanisms
- Claim processing and dispute resolution

## Technical Specifications

### Technology Stack
- **Blockchain**: Stacks (Bitcoin Layer 2)
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing Framework**: Vitest

### Key Metrics Tracked
- **COP (Coefficient of Performance)**: Heating output / Energy input
- **SCOP (Seasonal COP)**: Annual average COP accounting for seasonal variations
- **Energy Savings**: Actual vs. expected energy consumption reduction
- **Weather Normalization**: Temperature-adjusted performance metrics

## Getting Started

### Prerequisites
- [Clarinet](https://docs.hiro.so/clarinet) installed
- Node.js and npm
- Basic understanding of Clarity smart contracts

### Installation

```bash
# Clone the repository
git clone https://github.com/vffttt464-design/Heat-Pump-Performance-Guarantee.git
cd Heat-Pump-Performance-Guarantee

# Install dependencies
npm install

# Check contract syntax
clarinet check

# Run tests
npm test
```

### Development Workflow

```bash
# Create a new contract
clarinet contract new <contract-name>

# Run interactive console
clarinet console

# Deploy to testnet
clarinet deployments apply --testnet
```

## Contract Usage

### COP Oracle
```clarity
;; Submit COP reading
(contract-call? .cop-oracle submit-cop-reading 
    u350  ;; COP value (3.50 * 100)
    u20   ;; outdoor temp (celsius * 10)
    u150000) ;; energy consumed (watt-hours)
```

### Baseline Model
```clarity
;; Register baseline consumption
(contract-call? .baseline-model set-baseline
    u5000000) ;; annual kWh before retrofit (* 100)
```

### Guarantee Payout
```clarity
;; Process warranty claim
(contract-call? .guarantee-payout process-claim
    'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
    u8500) ;; 85% of expected performance
```

## Use Cases

### For Homeowners
- Guaranteed energy savings protection
- Transparent performance monitoring
- Automated claims processing
- Peace of mind with heat pump investments

### For Installers
- Differentiation through performance guarantees
- Risk mitigation with backstop mechanisms
- Customer trust building
- Reduced warranty dispute costs

### For Manufacturers
- Product quality assurance
- Real-world performance data collection
- Reduced traditional warranty overhead
- Enhanced brand reputation

## Roadmap

- [x] Core smart contract development
- [ ] Oracle integration for weather data
- [ ] IoT sensor integration
- [ ] Web dashboard for monitoring
- [ ] Mobile application
- [ ] Multi-region weather support
- [ ] Machine learning performance predictions
- [ ] Insurance partnership integrations

## Contributing

Contributions are welcome! Please read our contributing guidelines before submitting pull requests.

## Security Considerations

- All financial transactions are handled through escrow mechanisms
- Multi-signature requirements for large payouts
- Time-locked fund releases
- Oracle data validation and redundancy
- Regular security audits recommended before mainnet deployment

## License

MIT License - see LICENSE file for details

## Contact

Project maintained by vffttt464-design

- GitHub: [@vffttt464-design](https://github.com/vffttt464-design)
- Project Link: [https://github.com/vffttt464-design/Heat-Pump-Performance-Guarantee](https://github.com/vffttt464-design/Heat-Pump-Performance-Guarantee)

## Acknowledgments

- Stacks Foundation
- Clarity language documentation
- Heat pump industry standards (AHRI, ISO)
- Energy efficiency research community
