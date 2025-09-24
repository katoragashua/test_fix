// SPDX-License-Identifier: SEE LICENSE IN LICENSE
pragma solidity ^0.8.26;

import "forge-std/Test.sol";
import {StakingRewards} from "src/StakingRewards.sol";
import {IERC20} from "src/IERC20.sol ";
import {MockERC20} from "test/MockErc20.sol";

contract StakingTest is Test {
    StakingRewards staking;
    MockERC20 stakingToken;
    MockERC20 rewardToken;

    address owner = makeAddr("owner");
    address bob = makeAddr("bob");
    address dso = makeAddr("dso");

    function setUp() public {
        vm.startPrank(owner);
        stakingToken = new MockERC20();
        rewardToken = new MockERC20();
        staking = new StakingRewards(address(stakingToken), address(rewardToken));
        vm.stopPrank();
    }

    function test_alwaysPass() public {
        assertEq(staking.owner(), owner, "Wrong owner set");
        assertEq(address(staking.stakingToken()), address(stakingToken), "Wrong staking token address");
        assertEq(address(staking.rewardsToken()), address(rewardToken), "Wrong reward token address");
        assertTrue(true);
    }

    function test_cannot_stake_amount0() public {
        deal(address(stakingToken), bob, 10e18);
        vm.startPrank(bob);
        IERC20(address(stakingToken)).approve(address(staking), type(uint256).max);
        vm.expectRevert("amount = 0");
        staking.stake(0);
        vm.stopPrank();
    }

    function test_can_stake_successfully() public {
        deal(address(stakingToken), bob, 10e18);
        vm.startPrank(bob);
        IERC20(address(stakingToken)).approve(address(staking), type(uint256).max);
        uint256 _totalSupplyBeforeStaking = staking.totalSupply();
        staking.stake(5e18);
        assertEq(staking.balanceOf(bob), 5e18, "Amounts do not match");
        assertEq(staking.totalSupply(), _totalSupplyBeforeStaking + 5e18, "totalsupply didnt update correctly");
        vm.stopPrank();
    }

    function test_cannot_withdraw_amount0() public {
        vm.prank(bob);
        vm.expectRevert("amount = 0");
        staking.withdraw(0);
    }

    function test_can_withdraw_deposited_amount() public {
        test_can_stake_successfully();

        vm.startPrank(bob);
        uint256 userStakebefore = staking.balanceOf(bob);
        uint256 totalSupplyBefore = staking.totalSupply();
        staking.withdraw(2e18);
        assertEq(staking.balanceOf(bob), userStakebefore - 2e18, "Balance didnt update correctly");
        assertLt(staking.totalSupply(), totalSupplyBefore, "total supply didnt update correctly");
        vm.stopPrank();
    }

    function test_notify_Rewards() public {
        vm.expectRevert("not authorized");
        staking.setRewardsDuration(1 weeks);

        vm.prank(owner);
        staking.setRewardsDuration(1 weeks);
        assertEq(staking.duration(), 1 weeks, "duration not updated correctly");

        console.log("current time", block.timestamp);
        vm.warp(block.timestamp + 200);

        deal(address(rewardToken), owner, 100 ether);
        vm.startPrank(owner);
        IERC20(address(rewardToken)).transfer(address(staking), 100 ether);

        vm.expectRevert("reward rate = 0");
        staking.notifyRewardAmount(1);

        vm.expectRevert("reward amount > balance");
        staking.notifyRewardAmount(200 ether);

        staking.notifyRewardAmount(100 ether);
        assertEq(staking.rewardRate(), uint256(100 ether) / uint256(1 weeks));
        assertEq(staking.finishAt(), uint256(block.timestamp) + uint256(1 weeks));
        assertEq(staking.updatedAt(), block.timestamp);

        vm.expectRevert("reward duration not finished");
        staking.setRewardsDuration(1 weeks);
        vm.stopPrank();
    }

   function test_lastTimeRewardApplicable_beforeFinish() public {
    vm.prank(owner);
    staking.setRewardsDuration(1000);

    deal(address(rewardToken), owner, 100 ether);
    vm.prank(owner);
    rewardToken.transfer(address(staking), 100 ether);
    vm.prank(owner);
    staking.notifyRewardAmount(100 ether);

    uint256 newTime = block.timestamp + 500;
    vm.warp(newTime);
    assertEq(staking.lastTimeRewardApplicable(), newTime, "wrong lastTimeRewardApplicable before finish");
}

    function test_rewardPerToken_noStakes() public {
        assertEq(staking.rewardPerToken(), 0, "should be zero when no supply");
    }

    function test_earned_and_getReward_flow() public {
        deal(address(rewardToken), owner, 100 ether);
        vm.startPrank(owner);
        staking.setRewardsDuration(1 weeks);
        rewardToken.transfer(address(staking), 100 ether);
        staking.notifyRewardAmount(100 ether);
        vm.stopPrank();

        deal(address(stakingToken), bob, 10 ether);
        vm.startPrank(bob);
        stakingToken.approve(address(staking), type(uint256).max);
        staking.stake(10 ether);
        vm.stopPrank();

        vm.warp(block.timestamp + 3 days);

        uint256 earnedSoFar = staking.earned(bob);
        assertGt(earnedSoFar, 0, "earned should be > 0");

        vm.prank(bob);
        staking.getReward();

        assertEq(rewardToken.balanceOf(bob), earnedSoFar, "reward not transferred properly");
    }
}
