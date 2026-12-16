import React, { useState } from 'react';

type Stage = 'Raising' | 'Launched' | 'TaxClaimed';

export const App: React.FC = () => {
  const [stage, setStage] = useState<Stage>('Raising');
  const [taxBnb, setTaxBnb] = useState<number>(3.0);
  const [contribBps, setContribBps] = useState<number>(7000);

  const contribPool = Number(((taxBnb * contribBps) / 10000).toFixed(4));
  const creatorShare = Number((taxBnb - contribPool).toFixed(4));
  const stealthAliceBnb = Number(((contribPool * 1.0) / 1.5).toFixed(4));
  const stealthBobBnb = Number(((contribPool * 0.5) / 1.5).toFixed(4));

  return (
    <div className="shell">
      <header className="topbar">
        <div>
          <div className="badges">
            <span className="pill gold">BNB CHAIN PRIVACY HACKATHON</span>
            <span className="pill green">FLAP POOL LAUNCH TRACK ($5,000)</span>
            <span className="pill cyan">REAL IDirectLaunchVault + IStrategy · 6/6 FORGE + 128 FUZZ</span>
          </div>
          <h1>VeilFlap</h1>
          <p className="sub">
            Anonymous Fixed-Ticket Crowdfund Launcher (<code>StealthCrowdLauncher</code>) &amp; Unlinkable Swap-Tax Revenue Vault (<code>StealthRewardVault</code>) implementing Flap Pool Launch&apos;s canonical <code>IDirectLaunchVault</code> &amp; <code>IStrategy</code> specs.
          </p>
        </div>
        <div className="actions">
          <button className="primary" disabled={stage !== 'Raising'} onClick={() => setStage('Launched')}>1. Launch Flap V2 Pool</button>
          <button className="ok" disabled={stage !== 'Launched'} onClick={() => setStage('TaxClaimed')}>2. Relay Stealth Claims</button>
          <button className="ghost" onClick={() => setStage('Raising')}>Reset</button>
        </div>
      </header>

      <section className="card full">
        <svg viewBox="0 0 920 215" className="svg" role="img" aria-label="VeilFlap Unlinkable Stealth Architecture">
          <rect width="920" height="215" rx="14" fill="#090f1d" stroke="#1e293b" strokeWidth="1.5" />
          <g transform="translate(20, 22)">
            <rect width="205" height="170" rx="10" fill="#111827" stroke="#f0b90b" strokeWidth="1.5" />
            <text x="14" y="25" fill="#f0b90b" fontSize="11" fontWeight="700" fontFamily="monospace">1. ANONYMOUS TICKETS</text>
            <text x="14" y="48" fill="#e2e8f0" fontSize="11">Standardized 0.1 / 0.5 / 1.0 BNB</text>
            <text x="14" y="74" fill="#94a3b8" fontSize="10" fontFamily="monospace">Funder A: 1.0 BNB -&gt; hash(sA)</text>
            <text x="14" y="94" fill="#94a3b8" fontSize="10" fontFamily="monospace">Funder B: 0.5 BNB -&gt; hash(sB)</text>
            <rect x="12" y="114" width="181" height="42" rx="6" fill="#1e293b" />
            <text x="20" y="132" fill="#86efac" fontSize="9.8" fontFamily="monospace">ZERO mapping from funder</text>
            <text x="20" y="147" fill="#86efac" fontSize="9.8" fontFamily="monospace">to stealth receiver!</text>
          </g>
          <line x1="225" y1="107" x2="262" y2="107" stroke="#f0b90b" strokeWidth="2" />
          <g transform="translate(262, 22)">
            <rect width="228" height="170" rx="10" fill="#111827" stroke={stage !== 'Raising' ? '#38bdf8' : '#334155'} strokeWidth="1.6" />
            <text x="14" y="25" fill="#38bdf8" fontSize="11" fontWeight="700" fontFamily="monospace">2. FLAP DIRECT V2 POOL</text>
            <text x="14" y="48" fill="#e2e8f0" fontSize="11">IStrategy + IDirectLaunchVault</text>
            <text x="14" y="74" fill="#cbd5e1" fontSize="10" fontFamily="monospace">50% Supply + 1.5 BNB -&gt; V2 Pool</text>
            <text x="14" y="94" fill="#cbd5e1" fontSize="10" fontFamily="monospace">50% Supply -&gt; StealthLauncher</text>
            <text x="14" y="114" fill="#cbd5e1" fontSize="10" fontFamily="monospace">Tax Revenue ({taxBnb} BNB) -&gt; Vault</text>
            <rect x="12" y="128" width="204" height="28" rx="6" fill="#172554" />
            <text x="20" y="146" fill="#93c5fd" fontSize="10" fontFamily="monospace">Status: {stage.toUpperCase()}</text>
          </g>
          <line x1="490" y1="107" x2="528" y2="107" stroke={stage === 'TaxClaimed' ? '#4ade80' : '#475569'} strokeWidth="2" />
          <g transform="translate(528, 22)">
            <rect width="372" height="170" rx="10" fill="#111827" stroke={stage === 'TaxClaimed' ? '#4ade80' : '#334155'} strokeWidth="1.6" />
            <text x="14" y="25" fill="#4ade80" fontSize="11" fontWeight="700" fontFamily="monospace">3. RELAYED STEALTH CLAIMS (UNLINKABLE)</text>
            <text x="14" y="48" fill="#e2e8f0" fontSize="11">Fresh zero-history wallets receive tokens + tax BNB</text>
            <text x="14" y="76" fill="#4ade80" fontSize="10.2" fontFamily="monospace">Stealth Alice: 333.3M VFLAP + {stealthAliceBnb} BNB tax</text>
            <text x="14" y="98" fill="#4ade80" fontSize="10.2" fontFamily="monospace">Stealth Bob:   166.7M VFLAP + {stealthBobBnb} BNB tax</text>
            <text x="14" y="120" fill="#f0b90b" fontSize="10.2" fontFamily="monospace">Creator ({(10000 - contribBps) / 100}%): {creatorShare} BNB tax</text>
            <rect x="12" y="132" width="348" height="24" rx="6" fill="#1e293b" />
            <text x="20" y="148" fill="#86efac" fontSize="9.8" fontFamily="monospace">Original Funders hold 0 VFLAP &amp; 0 tax tx on BscScan ✓</text>
          </g>
        </svg>
      </section>

      <div className="grid">
        <section className="card">
          <h2>Flap Vault Revenue Simulator</h2>
          <div className="row">
            <label>Simulated V2 Swap Tax Revenue (BNB): <strong>{taxBnb} BNB</strong></label>
            <input type="range" min={0.5} max={10} step={0.5} value={taxBnb} onChange={(e) => setTaxBnb(Number(e.target.value))} />
          </div>
          <div className="row">
            <label>Contributor Revenue Share (<code>contributorBps</code>): <strong>{contribBps / 100}%</strong></label>
            <input type="range" min={1000} max={9000} step={500} value={contribBps} onChange={(e) => setContribBps(Number(e.target.value))} />
          </div>
          <div className="kv mono">
            <div><span>Stealth Contributors Pool</span><strong>{contribPool} BNB</strong></div>
            <div><span>Creator Transparent Share</span><strong>{creatorShare} BNB</strong></div>
            <div><span>Stealth Alice (1.0 / 1.5 ticket)</span><strong className="ok-txt">{stealthAliceBnb} BNB</strong></div>
            <div><span>Stealth Bob (0.5 / 1.5 ticket)</span><strong className="ok-txt">{stealthBobBnb} BNB</strong></div>
          </div>
        </section>
        <section className="card">
          <h2>Canonical Flap Pool Launch Compliance</h2>
          <ul className="list">
            <li><strong>Implements <code>IDirectLaunchVault</code>:</strong> Exposes dynamic <code>description()</code> and full <code>vaultUISchema()</code> so Flap&apos;s generic vault UI discovers <code>claimRevenueToStealth</code> automatically.</li>
            <li><strong>Implements <code>IStrategy</code>:</strong> Handles Portal&apos;s <code>initializeDistribution(token, amount, configData, salt)</code> and emits <code>FlapDistributionInitialized</code>.</li>
            <li><strong>Relayer-Friendly Gasless Privacy:</strong> Any third-party relayer can invoke <code>claimTokensToStealth</code> or <code>claimRevenueToStealth</code>; funds route strictly to the committed <code>stealthRecipient</code>.</li>
            <li><strong>Verified Conservation:</strong> <code>6/6</code> Foundry tests + <code>128</code> randomized fuzz runs prove <code>0</code> stuck BNB across multi-wave tax revenue distributions.</li>
          </ul>
        </section>
      </div>
    </div>
  );
};
