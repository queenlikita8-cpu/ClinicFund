# ClinicFund

## Overview

ClinicFund is a token-based fundraising platform designed specifically for rural clinics to raise funds for essential medical equipment. This decentralized system enables transparent, efficient, and secure fundraising campaigns that connect donors directly with rural healthcare facilities in need.

## System Architecture

### Core Components

1. **Equipment Registry Contract** - Manages medical equipment funding campaigns
2. **Donation Manager Contract** - Handles token-based donations and fund distribution

### Key Features

- **Campaign Creation**: Rural clinics can create fundraising campaigns for specific medical equipment
- **Token-Based Donations**: Standardized donation system using STX tokens
- **Transparent Tracking**: Real-time visibility into campaign progress and fund allocation
- **Equipment Verification**: Validation system for legitimate medical equipment requests
- **Automated Distribution**: Smart contract-based fund release upon campaign completion
- **Donor Rewards**: Recognition system for contributors to successful campaigns

### Smart Contract Functionality

#### Equipment Registry
- Register new equipment funding campaigns
- Set funding goals and campaign duration
- Track campaign progress and status
- Maintain equipment specifications and pricing
- Verify clinic authenticity and needs

#### Donation Manager
- Process token-based donations
- Track individual contributor records
- Manage fund escrow during campaign periods
- Execute automated fund distribution
- Handle refunds for unsuccessful campaigns

## Technology Stack

- **Blockchain**: Stacks (Bitcoin Layer 2)
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Vitest

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm
- Git

### Installation

1. Clone the repository
```bash
git clone <repository-url>
cd ClinicFund
```

2. Install dependencies
```bash
npm install
```

3. Check contract syntax
```bash
clarinet check
```

4. Run tests
```bash
npm test
```

## Project Structure

```
ClinicFund/
├── contracts/           # Smart contracts (.clar files)
├── tests/              # Contract tests
├── settings/           # Network configurations
├── Clarinet.toml       # Project configuration
└── package.json        # Node.js dependencies
```

## Use Cases

### For Rural Clinics
- Create targeted fundraising campaigns for specific medical equipment
- Provide transparency to potential donors about equipment needs
- Receive funds automatically upon successful campaign completion
- Build community support and awareness for healthcare needs

### For Donors
- Directly support rural healthcare infrastructure
- Track the impact of their contributions
- Participate in verified, transparent funding campaigns
- Receive recognition for supporting healthcare initiatives

## Campaign Types

- **Emergency Equipment**: Critical medical devices needed urgently
- **Diagnostic Tools**: Equipment for improved patient diagnosis
- **Treatment Devices**: Machines for patient care and treatment
- **Infrastructure**: Basic healthcare facility improvements

## Security Features

- Multi-signature verification for clinic registration
- Automated escrow system for donor protection
- Transparent fund tracking and allocation
- Time-locked campaign periods with automatic resolution

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Run tests to ensure functionality
5. Submit a pull request

## License

This project is open source and available under the MIT License.

## Contact

For questions and support, please open an issue in the GitHub repository.
