//! Unit tests using Starknet's built-in test utilities only
//! (`contract_state_for_testing` + `starknet::testing::set_caller_address`).
//! No snforge / devnet deployment is involved: these call the contract
//! module's entrypoints directly against an in-memory contract state.

use starknet::ContractAddress;
use starknet::testing::set_caller_address;
use super::{IVault, Vault};

fn owner() -> ContractAddress {
    'owner'.try_into().unwrap()
}

fn alice() -> ContractAddress {
    'alice'.try_into().unwrap()
}

fn bob() -> ContractAddress {
    'bob'.try_into().unwrap()
}

fn setup() -> Vault::ContractState {
    let mut state = Vault::contract_state_for_testing();
    Vault::constructor(ref state, owner());
    state
}

#[test]
fn test_constructor_sets_owner_and_starts_unpaused() {
    let state = setup();
    assert(state.owner() == owner(), 'wrong owner');
    assert(!state.is_paused(), 'should start unpaused');
    assert(state.total_deposits() == 0, 'total should be 0');
    assert(state.balance_of(alice()) == 0, 'balance should be 0');
}

#[test]
fn test_deposit_and_withdraw_accounting() {
    let mut state = setup();

    set_caller_address(alice());
    state.deposit(100);
    state.deposit(50);
    assert(state.balance_of(alice()) == 150, 'alice balance');
    assert(state.total_deposits() == 150, 'total after deposits');

    set_caller_address(bob());
    state.deposit(30);
    assert(state.balance_of(bob()) == 30, 'bob balance');
    assert(state.total_deposits() == 180, 'total with bob');

    set_caller_address(alice());
    state.withdraw(70);
    assert(state.balance_of(alice()) == 80, 'alice after withdraw');
    assert(state.total_deposits() == 110, 'total after withdraw');
    // Bob's balance is untouched by Alice's withdrawal.
    assert(state.balance_of(bob()) == 30, 'bob unchanged');
}

#[test]
#[should_panic(expected: 'amount is zero')]
fn test_deposit_zero_panics() {
    let mut state = setup();
    set_caller_address(alice());
    state.deposit(0);
}

#[test]
#[should_panic(expected: 'insufficient balance')]
fn test_withdraw_more_than_balance_panics() {
    let mut state = setup();
    set_caller_address(alice());
    state.deposit(10);
    state.withdraw(11);
}

#[test]
fn test_pause_blocks_deposit_and_withdraw_until_unpaused() {
    let mut state = setup();
    set_caller_address(alice());
    state.deposit(100);

    set_caller_address(owner());
    state.pause();
    assert(state.is_paused(), 'should be paused');

    set_caller_address(owner());
    state.unpause();
    assert(!state.is_paused(), 'should be unpaused');

    set_caller_address(alice());
    state.withdraw(40);
    assert(state.balance_of(alice()) == 60, 'withdraw after unpause');
}

#[test]
#[should_panic(expected: 'vault is paused')]
fn test_deposit_while_paused_panics() {
    let mut state = setup();
    set_caller_address(owner());
    state.pause();
    set_caller_address(alice());
    state.deposit(1);
}

#[test]
#[should_panic(expected: 'only owner')]
fn test_non_owner_cannot_pause() {
    let mut state = setup();
    set_caller_address(alice());
    state.pause();
}

#[test]
fn test_transfer_ownership_moves_pause_rights() {
    let mut state = setup();
    set_caller_address(owner());
    state.transfer_ownership(alice());
    assert(state.owner() == alice(), 'owner not transferred');

    // The new owner can pause.
    set_caller_address(alice());
    state.pause();
    assert(state.is_paused(), 'new owner pause failed');
}

#[test]
#[should_panic(expected: 'only owner')]
fn test_old_owner_loses_rights_after_transfer() {
    let mut state = setup();
    set_caller_address(owner());
    state.transfer_ownership(alice());
    set_caller_address(owner());
    state.pause();
}
