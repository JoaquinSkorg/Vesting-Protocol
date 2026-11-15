    const SEPOLIA_CHAIN_ID = 11155111;
    const TOKEN_ADDRESS = "0xf6fb0cb1239f958b5aa338b73ef35ecaeca56704";
    const VESTER_ADDRESS = "0x8d9d4e77660bc1f61aff8f332daf9abfccd706bb";
    const TOKEN_ABI = [
      "function totalSupply() view returns (uint256)", "function balanceOf(address) view returns (uint256)",
      "function approve(address,uint256) returns (bool)", "function allowance(address,address) view returns (uint256)"
    ];
    const VESTER_ABI = [
      "function owner() view returns (address)",
      "function schedules(address) view returns (uint256 totalAmount,uint256 startTime,uint256 cliff,uint256 duration,uint256 released,bool revocable,bool revoked)",
      "function vestedAmount(address) view returns (uint256)", "function claimable(address) view returns (uint256)",
      "function addBeneficiary(address,uint256,uint256,uint256,uint256,bool)", "function claim()", "function revoke(address)"
    ];
    let provider, signer, account, tokenRead, vesterRead, tokenWrite, vesterWrite;

    async function connectWallet() {
      if (!window.ethereum) return toast("MetaMask was not found. Install it to connect.", "err");
      try {
        await window.ethereum.request({ method: "eth_requestAccounts" });
        provider = new ethers.providers.Web3Provider(window.ethereum);
        const network = await provider.getNetwork();
        if (network.chainId !== SEPOLIA_CHAIN_ID) {
          document.getElementById("networkBanner").style.display = "block";
          await window.ethereum.request({ method: "wallet_switchEthereumChain", params: [{ chainId: "0xaa36a7" }] });
          provider = new ethers.providers.Web3Provider(window.ethereum);
        }
        signer = provider.getSigner();
        account = await signer.getAddress();
        tokenRead = new ethers.Contract(TOKEN_ADDRESS, TOKEN_ABI, provider);
        vesterRead = new ethers.Contract(VESTER_ADDRESS, VESTER_ABI, provider);
        tokenWrite = new ethers.Contract(TOKEN_ADDRESS, TOKEN_ABI, signer);
        vesterWrite = new ethers.Contract(VESTER_ADDRESS, VESTER_ABI, signer);
        document.getElementById("networkBanner").style.display = "none";
        document.getElementById("headerRight").innerHTML = `<div style="display:flex;align-items:center;gap:8px"><span class="pill pill-green">● Sepolia</span><span class="pill" style="background:#fff;border:1px solid var(--line)">${shortAddress(account)}</span><button class="btn btn-outline wallet-btn" onclick="disconnectWallet()">Disconnect</button></div>`;
        await refreshAll();
        window.ethereum.on("accountsChanged", () => location.reload());
        window.ethereum.on("chainChanged", () => location.reload());
      } catch (error) { toast(parseRevert(error), "err"); }
    }
    function disconnectWallet() { location.reload(); }
    async function refreshAll() { await Promise.all([refreshStats(), refreshSchedule()]); }
    async function refreshStats() {
      try {
        const [total, locked, mine] = await Promise.all([tokenRead.totalSupply(), tokenRead.balanceOf(VESTER_ADDRESS), tokenRead.balanceOf(account)]);
        document.getElementById("totalSupply").textContent = `${fmt(total)} BRS`;
        document.getElementById("vesterBalance").textContent = `${fmt(locked)} BRS`;
        document.getElementById("myBalance").textContent = `${fmt(mine)} BRS`;
        if ((await vesterRead.owner()).toLowerCase() === account.toLowerCase()) {
          document.getElementById("ownerPanel").style.display = "block";
          await refreshAllowance();
        }
      } catch (error) { console.error("Could not load protocol stats", error); }
    }
    async function refreshAllowance() {
      const allowance = await tokenRead.allowance(account, VESTER_ADDRESS);
      document.getElementById("allowanceInfo").textContent = `Current allowance: ${fmt(allowance)} BRS`;
    }
    async function refreshSchedule() {
      const content = document.getElementById("scheduleContent");
      if (!account) return;
      try {
        const [schedule, claimableAmount, vestedAmount] = await Promise.all([vesterRead.schedules(account), vesterRead.claimable(account), vesterRead.vestedAmount(account)]);
        if (schedule.totalAmount.isZero()) {
          document.getElementById("schedulePill").className = "pill pill-amber";
          document.getElementById("schedulePill").textContent = "No schedule";
          content.innerHTML = '<div class="empty"><strong>No allocation found yet.</strong>Your connected address does not have a Vestra schedule.</div>';
          return;
        }
        const total = Number(ethers.utils.formatEther(schedule.totalAmount));
        const released = Number(ethers.utils.formatEther(schedule.released));
        const vested = Number(ethers.utils.formatEther(vestedAmount));
        const claimableAmountNum = Number(ethers.utils.formatEther(claimableAmount));
        const percentage = Math.min(100, total ? vested / total * 100 : 0);
        const start = schedule.startTime.toNumber();
        const cliffEnd = start + schedule.cliff.toNumber();
        const end = start + schedule.duration.toNumber();
        const status = schedule.revoked ? "Revoked" : "Active";
        document.getElementById("schedulePill").className = `pill ${schedule.revoked ? "pill-red" : "pill-green"}`;
        document.getElementById("schedulePill").textContent = status;
        content.innerHTML = `<div class="schedule-top"><div><div class="claimable-label">Available to claim</div><div class="claimable-value">${number(claimableAmountNum)} BRS</div></div><span style="font-size:12px;color:var(--ink-soft)">${percentage.toFixed(1)}% vested</span></div>
          <div class="progress-meta"><span>Vesting progress</span><span>${number(vested)} / ${number(total)} BRS</span></div><div class="progress"><i style="width:${percentage}%"></i></div>
          <div class="schedule-grid"><div class="detail"><label>Total allocation</label><b>${number(total)} BRS</b></div><div class="detail"><label>Already claimed</label><b>${number(released)} BRS</b></div><div class="detail"><label>Schedule type</label><b>${schedule.revocable ? "Revocable" : "Locked"}</b></div><div class="detail"><label>Starts</label><b>${date(start)}</b></div><div class="detail"><label>Cliff ends</label><b>${date(cliffEnd)}</b></div><div class="detail"><label>Fully vested</label><b>${date(end)}</b></div></div>
          ${!schedule.revoked ? `<div class="claim-row"><small>${claimableAmountNum > 0 ? "Your unlocked BRS is ready." : "Nothing is claimable yet — check back after the cliff."}</small>${claimableAmountNum > 0 ? '<button class="btn btn-lime" id="claimBtn" onclick="claim()">Claim unlocked BRS →</button>' : ""}</div>` : '<div class="claim-row"><small>This schedule has been revoked. Any vested balance was paid out at revocation.</small></div>'}`;
      } catch (error) { console.error("Could not load schedule", error); content.innerHTML = '<div class="empty"><strong>Schedule unavailable.</strong>Refresh the page and try again.</div>'; }
    }
    async function approveBRS() {
      if (!signer) return toast("Connect your wallet first.", "err");
      const raw = document.getElementById("approveAmount").value;
      if (!raw || Number(raw) <= 0) return toast("Enter an approval amount greater than zero.", "err");
      await sendAction("approveBtn", "Approve BRS", async () => { const tx = await tokenWrite.approve(VESTER_ADDRESS, ethers.utils.parseEther(raw)); await tx.wait(); await refreshAllowance(); }, "Approval confirmed.");
    }
    async function addBeneficiary() {
      if (!signer) return toast("Connect your wallet first.", "err");
      const address = document.getElementById("bAddr").value.trim(), amount = document.getElementById("bAmount").value;
      const startInput = document.getElementById("bStart").value, cliffDays = Number(document.getElementById("bCliff").value) || 0, durationDays = Number(document.getElementById("bDuration").value) || 0;
      if (!ethers.utils.isAddress(address)) return toast("Enter a valid beneficiary address.", "err");
      if (!amount || Number(amount) <= 0) return toast("Enter an allocation greater than zero.", "err");
      if (!startInput) return toast("Select a start date.", "err");
      if (durationDays <= cliffDays || durationDays <= 0) return toast("Duration must be greater than the cliff.", "err");
      const start = Math.floor(new Date(startInput).getTime() / 1000);
      if (start < Math.floor(Date.now() / 1000)) return toast("Start date cannot be in the past.", "err");
      await sendAction("addBenBtn", "Create schedule →", async () => { const tx = await vesterWrite.addBeneficiary(address, ethers.utils.parseEther(amount), start, cliffDays * 86400, durationDays * 86400, document.getElementById("bRevocable").checked); await tx.wait(); await refreshAll(); }, "Schedule created.");
    }
    async function claim() {
      if (!signer) return toast("Connect your wallet first.", "err");
      await sendAction("claimBtn", "Claim unlocked BRS →", async () => { const tx = await vesterWrite.claim(); await tx.wait(); await refreshAll(); }, "Tokens claimed.");
    }
    async function revoke() {
      if (!signer) return toast("Connect your wallet first.", "err");
      const address = document.getElementById("revokeAddr").value.trim();
      if (!ethers.utils.isAddress(address)) return toast("Enter a valid beneficiary address.", "err");
      await sendAction("revokeBtn", "Revoke", async () => { const tx = await vesterWrite.revoke(address); await tx.wait(); await refreshAll(); }, "Schedule revoked.");
    }
    async function sendAction(id, label, action, success) {
      const button = document.getElementById(id); button.disabled = true; button.innerHTML = '<span class="spinner"></span> Confirming';
      try { toast("Waiting for wallet confirmation...", "info"); await action(); toast(success, "ok"); } catch (error) { toast(parseRevert(error), "err"); } finally { button.disabled = false; button.textContent = label; }
    }
    function fmt(value) { return number(Number(ethers.utils.formatEther(value))); }
    function number(value) { return value.toLocaleString(undefined, { maximumFractionDigits: 4 }); }
    function date(timestamp) { return new Date(timestamp * 1000).toLocaleDateString(undefined, { month: "short", day: "numeric", year: "numeric" }); }
    function shortAddress(address) { return `${address.slice(0, 6)}...${address.slice(-4)}`; }
    let toastTimer;
    function toast(message, type = "info") { const element = document.getElementById("toast"); element.textContent = message; element.className = `toast show ${type}`; clearTimeout(toastTimer); toastTimer = setTimeout(() => element.className = "toast", 4500); }
    function parseRevert(error) {
      const message = error?.reason || error?.data?.message || error?.message || "Transaction failed";
      const known = [["BeneficiaryAlreadyExists", "This address already has a schedule."], ["NothingToClaim", "Nothing is claimable yet."], ["ScheduleNotRevocable", "This schedule is not revocable."], ["AlreadyRevoked", "This schedule was already revoked."], ["InvalidDuration", "Duration must be greater than the cliff."], ["AmountMustBeMoreThanZero", "Amount must be greater than zero."], ["NotABeneficiary", "This address has no vesting schedule."], ["user rejected", "Transaction rejected in your wallet."]];
      const match = known.find(([key]) => message.includes(key));
      return match ? match[1] : message.length > 130 ? `${message.slice(0, 130)}…` : message;
    }
    window.addEventListener("DOMContentLoaded", async () => {
      try {
        const rpc = new ethers.providers.JsonRpcProvider("https://ethereum-sepolia-rpc.publicnode.com");
        tokenRead = new ethers.Contract(TOKEN_ADDRESS, TOKEN_ABI, rpc);
        const [total, locked] = await Promise.all([tokenRead.totalSupply(), tokenRead.balanceOf(VESTER_ADDRESS)]);
        document.getElementById("totalSupply").textContent = `${fmt(total)} BRS`;
        document.getElementById("vesterBalance").textContent = `${fmt(locked)} BRS`;
      } catch (error) { console.error("Could not load public protocol stats", error); }
    });
