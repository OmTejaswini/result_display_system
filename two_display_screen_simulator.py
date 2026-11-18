"""
Two-Display Screen Simulator for Result Display System
======================================================
Simulates the two physical election display systems:
  - DISPLAY-1: Listens on 127.0.0.5:65433 (Shows CU1 + CU2 live feed & Cumulative Totals)
  - DISPLAY-2: Listens on 127.0.0.6:65433 (Shows CU3 + CU4 live feed & Cumulative Totals)

Features:
  - Full tabular layout for assigned CUs and Cumulative Totals across all 4 CUs
  - Fixed summary footers showing column totals and grand total
  - Real-time CU connection pills & Master connection indicator
  - Graceful default state (CAND-1 to CAND-16) when master connects before poll data
  - Collapsible diagnostics/raw JSON log drawer
"""

import json
import queue
import re
import socket
import threading
import tkinter as tk
from tkinter import ttk
from datetime import datetime

# ---------------- CONFIGURATION ----------------
DISPLAY_CONFIG = [
    ("DISPLAY-1", "127.0.0.5", 65433, ["CU1", "CU2"]),
    ("DISPLAY-2", "127.0.0.6", 65433, ["CU3", "CU4"]),
]
ALL_CU_IDS = ["CU1", "CU2", "CU3", "CU4"]
DEFAULT_CANDIDATE_COUNT = 16
# ------------------------------------------------


def natural_sort_key(s):
    """Natural sort key so CAND-2 comes before CAND-10."""
    return [int(text) if text.isdigit() else text.lower() for text in re.split(r'(\d+)', str(s))]


class DisplayWindow:
    def __init__(self, root, display_name, host, port, assigned_cus):
        self.root = root
        self.display_name = display_name
        self.host = host
        self.port = port
        self.assigned_cus = assigned_cus
        self.other_cus = [c for c in ALL_CU_IDS if c not in assigned_cus]

        self.events = queue.Queue()
        self.stop_event = threading.Event()
        self.server_socket = None
        self.client_socket = None

        # Data state
        self.cu_counts = {cu: {} for cu in ALL_CU_IDS}
        self.totals = {}
        self.cu_status = {cu: False for cu in ALL_CU_IDS}
        self.candidate_names = []
        self.packet_count = 0
        self.last_update_time = "Never"
        self.log_drawer_visible = False

        # Colors (Slate / Indigo dark theme matching election display systems)
        self.C_BG = "#0B1120"           # Deep space slate
        self.C_PANEL_BG = "#1E293B"     # Card slate
        self.C_HEADER_BG = "#1E1B4B"    # Deep indigo
        self.C_HEADER_BORDER = "#312E81"
        self.C_ROW_EVEN = "#1E293B"     # Alternating row 1
        self.C_ROW_ODD = "#162032"      # Alternating row 2
        self.C_ROW_HIGHLIGHT = "#2E2A66"
        self.C_TEXT = "#F8FAFC"
        self.C_TEXT_MUTED = "#94A3B8"
        self.C_BORDER = "#334155"
        self.C_SUCCESS = "#10B981"
        self.C_WARNING = "#F59E0B"
        self.C_DANGER = "#EF4444"
        self.C_BLUE = "#38BDF8"
        self.C_INDIGO = "#818CF8"
        self.C_EMERALD = "#34D399"
        self.C_AMBER = "#FBBF24"

        self.CU_COLORS = {
            "CU1": self.C_INDIGO,
            "CU2": self.C_BLUE,
            "CU3": self.C_EMERALD,
            "CU4": self.C_AMBER,
        }

        # Window configuration
        root.title(f"{display_name} — Result Display System ({' + '.join(assigned_cus)})")
        root.geometry("1100x720")
        root.minsize(920, 600)
        root.configure(bg=self.C_BG)

        # Build UI layout
        self._setup_styles()
        self._build_header()
        self._build_tables()
        self._build_status_bar()
        self._build_log_drawer()

        # Initial default table population
        self._populate_default_candidates()

        # Start networking
        root.protocol("WM_DELETE_WINDOW", self.close)
        self.root.after(100, self.process_events)
        threading.Thread(target=self.server_loop, daemon=True).start()

    # ── Style Setup ──────────────────────────────────────────────────────────

    def _setup_styles(self):
        self.style = ttk.Style(self.root)
        try:
            self.style.theme_use("clam")
        except tk.TclError:
            pass

        # Left Treeview
        self.style.configure(
            "Left.Treeview",
            background=self.C_ROW_EVEN,
            foreground=self.C_TEXT,
            fieldbackground=self.C_ROW_EVEN,
            rowheight=26,
            font=("Segoe UI", 10),
            borderwidth=0,
        )
        self.style.configure(
            "Left.Treeview.Heading",
            background="#0F172A",
            foreground="#CBD5E1",
            font=("Segoe UI", 10, "bold"),
            relief="flat",
            padding=4,
        )
        self.style.map(
            "Left.Treeview.Heading",
            background=[("active", "#1E293B")],
            foreground=[("active", "#FFFFFF")],
        )

        # Right Treeview
        self.style.configure(
            "Right.Treeview",
            background=self.C_ROW_EVEN,
            foreground=self.C_TEXT,
            fieldbackground=self.C_ROW_EVEN,
            rowheight=26,
            font=("Segoe UI", 10),
            borderwidth=0,
        )
        self.style.configure(
            "Right.Treeview.Heading",
            background="#0F172A",
            foreground="#CBD5E1",
            font=("Segoe UI", 10, "bold"),
            relief="flat",
            padding=4,
        )
        self.style.map(
            "Right.Treeview.Heading",
            background=[("active", "#1E293B")],
            foreground=[("active", "#FFFFFF")],
        )

    # ── Header ───────────────────────────────────────────────────────────────

    def _build_header(self):
        header_outer = tk.Frame(self.root, bg=self.C_HEADER_BORDER, height=76)
        header_outer.pack(fill="x", padx=10, pady=(10, 6))

        header = tk.Frame(header_outer, bg=self.C_HEADER_BG, padx=16, pady=10)
        header.pack(fill="x", padx=1, pady=1)

        # Left: Title + subtitle
        left_box = tk.Frame(header, bg=self.C_HEADER_BG)
        left_box.pack(side="left", fill="y")

        title_row = tk.Frame(left_box, bg=self.C_HEADER_BG)
        title_row.pack(anchor="w")

        tk.Label(
            title_row,
            text=f"{self.display_name}",
            bg=self.C_HEADER_BG,
            fg="white",
            font=("Segoe UI", 20, "bold"),
        ).pack(side="left")

        # Badge indicating assigned CUs
        cu_badge_text = f" { ' + '.join(self.assigned_cus) } "
        tk.Label(
            title_row,
            text=cu_badge_text,
            bg="#3730A3",
            fg="#E0E7FF",
            font=("Segoe UI", 10, "bold"),
            padx=8,
            pady=2,
        ).pack(side="left", padx=(10, 0))

        tk.Label(
            left_box,
            text=f"Live Feed for { ' & '.join(self.assigned_cus) }  •  Cumulative Totals (All CUs)",
            bg=self.C_HEADER_BG,
            fg=self.C_TEXT_MUTED,
            font=("Segoe UI", 9),
        ).pack(anchor="w", pady=(2, 0))

        # Right: Connection status & Grand Total
        right_box = tk.Frame(header, bg=self.C_HEADER_BG)
        right_box.pack(side="right", fill="y")

        # Top row of right box: master status & grand total badge
        status_row = tk.Frame(right_box, bg=self.C_HEADER_BG)
        status_row.pack(anchor="e")

        self.master_status_lbl = tk.Label(
            status_row,
            text=f"○ WAITING FOR MASTER: {self.host}:{self.port}",
            bg="#2A1B0E",
            fg=self.C_WARNING,
            font=("Segoe UI", 9, "bold"),
            padx=10,
            pady=3,
        )
        self.master_status_lbl.pack(side="left", padx=(0, 10))

        # Grand total counter badge
        total_frame = tk.Frame(status_row, bg="#312E81", padx=10, pady=2)
        total_frame.pack(side="left")

        tk.Label(
            total_frame,
            text="TOTAL VOTES:",
            bg="#312E81",
            fg="#C7D2FE",
            font=("Segoe UI", 8, "bold"),
        ).pack(side="left", padx=(0, 6))

        self.grand_total_badge = tk.Label(
            total_frame,
            text="0",
            bg="#312E81",
            fg="#FFFFFF",
            font=("Consolas", 14, "bold"),
        )
        self.grand_total_badge.pack(side="left")

        # Bottom row of right box: CU indicators (CU1, CU2, CU3, CU4)
        cu_row = tk.Frame(right_box, bg=self.C_HEADER_BG)
        cu_row.pack(anchor="e", pady=(6, 0))

        self.cu_indicators = {}
        for cu in ALL_CU_IDS:
            badge = tk.Label(
                cu_row,
                text=f"● {cu}: OFF",
                bg="#1E293B",
                fg="#64748B",
                font=("Segoe UI", 8, "bold"),
                padx=6,
                pady=1,
            )
            badge.pack(side="left", padx=3)
            self.cu_indicators[cu] = badge

    # ── Tables (Side-by-Side) ────────────────────────────────────────────────

    def _build_tables(self):
        container = tk.Frame(self.root, bg=self.C_BG)
        container.pack(fill="both", expand=True, padx=10, pady=(0, 6))

        container.columnconfigure(0, weight=1, uniform="group")
        container.columnconfigure(1, weight=1, uniform="group")
        container.rowconfigure(0, weight=1)

        # ──────── LEFT PANEL (Assigned CUs) ────────
        left_card = tk.Frame(container, bg=self.C_PANEL_BG, highlightbackground=self.C_BORDER, highlightthickness=1)
        left_card.grid(row=0, column=0, sticky="nsew", padx=(0, 5))

        # Title banner
        left_banner = tk.Frame(left_card, bg="#0F172A", padx=12, pady=7)
        left_banner.pack(fill="x")

        tk.Label(
            left_banner,
            text=f"ASSIGNED CUs: { ' & '.join(self.assigned_cus) } — LIVE VOTE FEED",
            bg="#0F172A",
            fg="#93C5FD",
            font=("Segoe UI", 10, "bold"),
        ).pack(side="left")

        self.left_sub_status = tk.Label(
            left_banner,
            text="Waiting for votes...",
            bg="#0F172A",
            fg=self.C_TEXT_MUTED,
            font=("Segoe UI", 8),
        )
        self.left_sub_status.pack(side="right")

        # Treeview for Left Panel
        cu1_col, cu2_col = self.assigned_cus[0], self.assigned_cus[1]
        self.left_cols = ("num", "candidate", cu1_col, cu2_col, "subtotal")

        tree_frame_left = tk.Frame(left_card, bg=self.C_PANEL_BG)
        tree_frame_left.pack(fill="both", expand=True)

        self.left_tree = ttk.Treeview(
            tree_frame_left,
            columns=self.left_cols,
            show="headings",
            style="Left.Treeview",
            selectmode="none",
        )
        self.left_tree.heading("num", text="#", anchor="center")
        self.left_tree.heading("candidate", text="Candidate Name", anchor="w")
        self.left_tree.heading(cu1_col, text=f"{cu1_col} Votes", anchor="center")
        self.left_tree.heading(cu2_col, text=f"{cu2_col} Votes", anchor="center")
        self.left_tree.heading("subtotal", text="Subtotal", anchor="center")

        self.left_tree.column("num", width=36, anchor="center", stretch=False)
        self.left_tree.column("candidate", width=180, anchor="w", stretch=True)
        self.left_tree.column(cu1_col, width=95, anchor="center", stretch=False)
        self.left_tree.column(cu2_col, width=95, anchor="center", stretch=False)
        self.left_tree.column("subtotal", width=105, anchor="center", stretch=False)

        left_scroll = ttk.Scrollbar(tree_frame_left, orient="vertical", command=self.left_tree.yview)
        self.left_tree.configure(yscrollcommand=left_scroll.set)
        self.left_tree.pack(side="left", fill="both", expand=True)
        left_scroll.pack(side="right", fill="y")

        # Pinned Footer for Left Panel
        self.left_footer = tk.Frame(left_card, bg="#0F172A", padx=10, pady=8, highlightbackground=self.C_BORDER, highlightthickness=1)
        self.left_footer.pack(fill="x")

        tk.Label(
            self.left_footer,
            text="TOTAL VOTES",
            bg="#0F172A",
            fg="white",
            font=("Segoe UI", 10, "bold"),
        ).pack(side="left")

        self.left_subtotal_lbl = tk.Label(
            self.left_footer,
            text="0",
            bg="#0F172A",
            fg=self.C_BLUE,
            font=("Consolas", 12, "bold"),
        )
        self.left_subtotal_lbl.pack(side="right", padx=(10, 0))

        self.left_cu2_lbl = tk.Label(
            self.left_footer,
            text=f"{cu2_col}: 0",
            bg="#0F172A",
            fg=self.CU_COLORS[cu2_col],
            font=("Consolas", 10, "bold"),
        )
        self.left_cu2_lbl.pack(side="right", padx=(10, 0))

        self.left_cu1_lbl = tk.Label(
            self.left_footer,
            text=f"{cu1_col}: 0",
            bg="#0F172A",
            fg=self.CU_COLORS[cu1_col],
            font=("Consolas", 10, "bold"),
        )
        self.left_cu1_lbl.pack(side="right", padx=(10, 0))

        # ──────── RIGHT PANEL (Cumulative Totals) ────────
        right_card = tk.Frame(container, bg=self.C_PANEL_BG, highlightbackground=self.C_BORDER, highlightthickness=1)
        right_card.grid(row=0, column=1, sticky="nsew", padx=(5, 0))

        # Title banner
        right_banner = tk.Frame(right_card, bg="#0F172A", padx=12, pady=7)
        right_banner.pack(fill="x")

        tk.Label(
            right_banner,
            text="CUMULATIVE TOTALS — ALL 4 CUs (CU1+CU2+CU3+CU4)",
            bg="#0F172A",
            fg="#A7F3D0",
            font=("Segoe UI", 10, "bold"),
        ).pack(side="left")

        self.right_sub_status = tk.Label(
            right_banner,
            text="Ranked by Total Votes",
            bg="#0F172A",
            fg=self.C_TEXT_MUTED,
            font=("Segoe UI", 8),
        )
        self.right_sub_status.pack(side="right")

        # Treeview for Right Panel
        self.right_cols = ("rank", "candidate", "cu1", "cu2", "cu3", "cu4", "total", "share")
        tree_frame_right = tk.Frame(right_card, bg=self.C_PANEL_BG)
        tree_frame_right.pack(fill="both", expand=True)

        self.right_tree = ttk.Treeview(
            tree_frame_right,
            columns=self.right_cols,
            show="headings",
            style="Right.Treeview",
            selectmode="none",
        )
        self.right_tree.heading("rank", text="Rank", anchor="center")
        self.right_tree.heading("candidate", text="Candidate Name", anchor="w")
        self.right_tree.heading("cu1", text="CU1", anchor="center")
        self.right_tree.heading("cu2", text="CU2", anchor="center")
        self.right_tree.heading("cu3", text="CU3", anchor="center")
        self.right_tree.heading("cu4", text="CU4", anchor="center")
        self.right_tree.heading("total", text="Total Votes", anchor="center")
        self.right_tree.heading("share", text="Vote %", anchor="center")

        self.right_tree.column("rank", width=42, anchor="center", stretch=False)
        self.right_tree.column("candidate", width=140, anchor="w", stretch=True)
        self.right_tree.column("cu1", width=50, anchor="center", stretch=False)
        self.right_tree.column("cu2", width=50, anchor="center", stretch=False)
        self.right_tree.column("cu3", width=50, anchor="center", stretch=False)
        self.right_tree.column("cu4", width=50, anchor="center", stretch=False)
        self.right_tree.column("total", width=85, anchor="center", stretch=False)
        self.right_tree.column("share", width=55, anchor="center", stretch=False)

        right_scroll = ttk.Scrollbar(tree_frame_right, orient="vertical", command=self.right_tree.yview)
        self.right_tree.configure(yscrollcommand=right_scroll.set)
        self.right_tree.pack(side="left", fill="both", expand=True)
        right_scroll.pack(side="right", fill="y")

        # Pinned Footer for Right Panel
        self.right_footer = tk.Frame(right_card, bg="#0F172A", padx=10, pady=8, highlightbackground=self.C_BORDER, highlightthickness=1)
        self.right_footer.pack(fill="x")

        tk.Label(
            self.right_footer,
            text="GRAND TOTAL (ALL 4 CUs)",
            bg="#0F172A",
            fg="white",
            font=("Segoe UI", 10, "bold"),
        ).pack(side="left")

        self.right_grand_total_lbl = tk.Label(
            self.right_footer,
            text="0 Votes (100%)",
            bg="#0F172A",
            fg=self.C_EMERALD,
            font=("Consolas", 12, "bold"),
        )
        self.right_grand_total_lbl.pack(side="right")

    # ── Status Bar ────────────────────────────────────────────────────────────

    def _build_status_bar(self):
        self.status_bar = tk.Frame(self.root, bg="#0F172A", padx=12, pady=5)
        self.status_bar.pack(fill="x", side="bottom")

        self.status_msg_lbl = tk.Label(
            self.status_bar,
            text="System Initialized. Waiting for Master connection...",
            bg="#0F172A",
            fg=self.C_TEXT_MUTED,
            font=("Segoe UI", 9),
        )
        self.status_msg_lbl.pack(side="left")

        self.log_toggle_btn = tk.Button(
            self.status_bar,
            text="Show Raw Logs ▼",
            bg="#1E293B",
            fg=self.C_TEXT_MUTED,
            activebackground="#334155",
            activeforeground="white",
            font=("Segoe UI", 8),
            relief="flat",
            padx=8,
            pady=1,
            command=self._toggle_log_drawer,
        )
        self.log_toggle_btn.pack(side="right")

        self.update_time_lbl = tk.Label(
            self.status_bar,
            text="Last sync: Never",
            bg="#0F172A",
            fg=self.C_TEXT_MUTED,
            font=("Segoe UI", 9),
        )
        self.update_time_lbl.pack(side="right", padx=(0, 16))

    # ── Collapsible Log Drawer ────────────────────────────────────────────────

    def _build_log_drawer(self):
        self.log_drawer = tk.Frame(self.root, bg="#080E1A", height=130, padx=10, pady=6)
        # Hidden by default

        tk.Label(
            self.log_drawer,
            text="DIAGNOSTIC / PROTOCOL RAW LOGS",
            bg="#080E1A",
            fg="#64748B",
            font=("Segoe UI", 8, "bold"),
        ).pack(anchor="w")

        self.log_list = tk.Listbox(
            self.log_drawer,
            bg="#0B132B",
            fg="#94A3B8",
            font=("Consolas", 9),
            height=5,
            borderwidth=0,
            highlightthickness=0,
        )
        self.log_list.pack(fill="both", expand=True, pady=(3, 0))

    def _toggle_log_drawer(self):
        self.log_drawer_visible = not self.log_drawer_visible
        if self.log_drawer_visible:
            self.log_drawer.pack(fill="x", side="bottom", before=self.status_bar)
            self.log_toggle_btn.config(text="Hide Raw Logs ▲")
        else:
            self.log_drawer.pack_forget()
            self.log_toggle_btn.config(text="Show Raw Logs ▼")

    # ── Default Candidates ───────────────────────────────────────────────────

    def _populate_default_candidates(self):
        """Pre-populate candidate slots CAND-1 through CAND-16 with 0 votes."""
        default_names = [f"CAND-{i}" for i in range(1, DEFAULT_CANDIDATE_COUNT + 1)]
        self._render_tables(default_names, is_placeholder=True)

    # ── Data Rendering ───────────────────────────────────────────────────────

    def _render_tables(self, candidate_list, is_placeholder=False):
        # 1. Left Treeview
        for item in self.left_tree.get_children():
            self.left_tree.delete(item)

        cu1, cu2 = self.assigned_cus[0], self.assigned_cus[1]
        cu1_total = 0
        cu2_total = 0
        subtotal_sum = 0

        for i, name in enumerate(candidate_list, 1):
            c1_votes = self.cu_counts.get(cu1, {}).get(name, 0)
            c2_votes = self.cu_counts.get(cu2, {}).get(name, 0)
            sub = c1_votes + c2_votes

            cu1_total += c1_votes
            cu2_total += c2_votes
            subtotal_sum += sub

            tag = "even" if i % 2 == 0 else "odd"
            self.left_tree.insert(
                "",
                "end",
                values=(f"{i}", name, f"{c1_votes:,}", f"{c2_votes:,}", f"{sub:,}"),
                tags=(tag,),
            )

        self.left_tree.tag_configure("even", background=self.C_ROW_EVEN)
        self.left_tree.tag_configure("odd", background=self.C_ROW_ODD)

        # Update left footer
        self.left_cu1_lbl.config(text=f"{cu1}: {cu1_total:,}")
        self.left_cu2_lbl.config(text=f"{cu2}: {cu2_total:,}")
        self.left_subtotal_lbl.config(text=f"Subtotal: {subtotal_sum:,}")

        if is_placeholder:
            self.left_sub_status.config(text="Default candidate slots (Awaiting votes)")
        else:
            self.left_sub_status.config(text=f"{len(candidate_list)} Candidates Active")

        # 2. Right Treeview (Ranked by cumulative total descending)
        for item in self.right_tree.get_children():
            self.right_tree.delete(item)

        # Calculate Grand Total across all 4 CUs
        grand_total = 0
        for name in candidate_list:
            t = self.totals.get(name)
            if t is None:
                t = sum(self.cu_counts.get(cu, {}).get(name, 0) for cu in ALL_CU_IDS)
            grand_total += t

        # Sort candidates descending by total votes
        def get_cand_total(cand):
            t = self.totals.get(cand)
            if t is not None:
                return t
            return sum(self.cu_counts.get(cu, {}).get(cand, 0) for cu in ALL_CU_IDS)

        sorted_candidates = sorted(
            candidate_list,
            key=lambda c: (-get_cand_total(c), natural_sort_key(c))
        )

        cu_sums = {cu: 0 for cu in ALL_CU_IDS}

        for rank, name in enumerate(sorted_candidates, 1):
            v1 = self.cu_counts.get("CU1", {}).get(name, 0)
            v2 = self.cu_counts.get("CU2", {}).get(name, 0)
            v3 = self.cu_counts.get("CU3", {}).get(name, 0)
            v4 = self.cu_counts.get("CU4", {}).get(name, 0)
            tot = self.totals.get(name, v1 + v2 + v3 + v4)

            cu_sums["CU1"] += v1
            cu_sums["CU2"] += v2
            cu_sums["CU3"] += v3
            cu_sums["CU4"] += v4

            share = (tot / grand_total * 100.0) if grand_total > 0 else 0.0

            tag = "lead" if rank == 1 and tot > 0 else ("even" if rank % 2 == 0 else "odd")

            self.right_tree.insert(
                "",
                "end",
                values=(
                    f"#{rank}",
                    name,
                    f"{v1:,}",
                    f"{v2:,}",
                    f"{v3:,}",
                    f"{v4:,}",
                    f"{tot:,}",
                    f"{share:.1f}%",
                ),
                tags=(tag,),
            )

        self.right_tree.tag_configure("even", background=self.C_ROW_EVEN)
        self.right_tree.tag_configure("odd", background=self.C_ROW_ODD)
        self.right_tree.tag_configure("lead", background=self.C_ROW_HIGHLIGHT, foreground="#FCD34D")

        # Update right footer & grand total badge
        self.right_grand_total_lbl.config(text=f"{grand_total:,} Votes (100%)")
        self.grand_total_badge.config(text=f"{grand_total:,}")

    # ── Protocol Message Processing ──────────────────────────────────────────

    def handle_incoming_message(self, message):
        now_str = datetime.now().strftime("%H:%M:%S")
        self.last_update_time = now_str
        self.packet_count += 1
        self.update_time_lbl.config(text=f"Last sync: {now_str}")

        # Trigger message
        if message == "START_DISPLAY":
            print(f"[{self.display_name}] [STAGE 6: TRIGGER] ← Received START_DISPLAY trigger from Master at {now_str}")
            self.log_list.insert(tk.END, f"[{now_str}] [STAGE 6: TRIGGER] START_DISPLAY received from Master")
            self.log_list.yview_moveto(1)
            self.status_msg_lbl.config(
                text=f"● [STAGE 6: ACTIVE] Display session started by Master at {now_str}. Waiting for poll data.",
                fg=self.C_BLUE,
            )
            return

        # Add to raw log
        self.log_list.insert(tk.END, f"[{now_str}] [STAGE 7: RECV] {len(message)} chars: {message[:90]}...")
        self.log_list.yview_moveto(1)

        # JSON payload
        try:
            decoded = json.loads(message)
        except json.JSONDecodeError:
            print(f"[{self.display_name}] [STAGE 7: PARSE-ERROR] ✗ Non-JSON payload: {message[:80]}")
            self.status_msg_lbl.config(text=f"[PARSE-ERROR] Non-JSON payload: {message[:60]}", fg=self.C_WARNING)
            return

        msg_type = decoded.get("type")

        if msg_type == "SNAPSHOT":
            self._process_snapshot(decoded)
        elif msg_type == "CU_STATUS":
            self._process_cu_status(decoded)
        else:
            print(f"[{self.display_name}] [STAGE 7: UNKNOWN] Received type: {msg_type} at {now_str}")
            self.status_msg_lbl.config(text=f"Received {msg_type or 'JSON'} at {now_str}")

    def _process_snapshot(self, decoded):
        now_str = datetime.now().strftime("%H:%M:%S")

        raw_cu_counts = decoded.get("cu_counts", {})
        for cu, counts in raw_cu_counts.items():
            if cu in self.cu_counts:
                self.cu_counts[cu] = {k: int(v) for k, v in counts.items()}

        raw_totals = decoded.get("totals", {})
        self.totals = {k: int(v) for k, v in raw_totals.items()}

        raw_status = decoded.get("cu_status", {})
        for cu, status in raw_status.items():
            self.cu_status[cu] = bool(status)
            self._update_cu_indicator(cu, bool(status))

        # Determine candidates
        cand_names = decoded.get("candidate_names")
        if not cand_names:
            all_cands = set(self.totals.keys())
            for counts in self.cu_counts.values():
                all_cands.update(counts.keys())
            cand_names = sorted(list(all_cands), key=natural_sort_key)

        grand = sum(self.totals.values()) if self.totals else 0
        c1_name, c2_name = self.assigned_cus[0], self.assigned_cus[1]
        c1_tot = sum(self.cu_counts.get(c1_name, {}).values())
        c2_tot = sum(self.cu_counts.get(c2_name, {}).values())

        if not cand_names:
            # No candidates in snapshot yet — keep default CAND-1..16
            self._populate_default_candidates()
            print(
                f"[{self.display_name}] [STAGE 7: SNAPSHOT] Initial zero-state snapshot applied at {now_str}. "
                f"Awaiting CU poll results from Master..."
            )
            self.status_msg_lbl.config(
                text=f"● [STAGE 7: CONNECTED] Initial snapshot applied at {now_str} (Waiting for CU counting data)",
                fg=self.C_TEXT_MUTED,
            )
        else:
            self.candidate_names = cand_names
            self._render_tables(self.candidate_names, is_placeholder=False)
            print(
                f"[{self.display_name}] [STAGE 7: RENDER] ✓ SNAPSHOT #{self.packet_count} rendered: "
                f"Left feed ({c1_name}={c1_tot}, {c2_name}={c2_tot}, Subtotal={c1_tot + c2_tot}) | "
                f"Right Grand Total={grand} across {len(cand_names)} candidates"
            )
            self.status_msg_lbl.config(
                text=f"● [STAGE 7: LIVE] SNAPSHOT #{self.packet_count} rendered at {now_str} • "
                     f"{c1_name}+{c2_name}: {c1_tot + c2_tot:,} votes • Grand Total: {grand:,} votes",
                fg=self.C_SUCCESS,
            )

    def _process_cu_status(self, decoded):
        cu_id = decoded.get("cu_id")
        connected = bool(decoded.get("connected", False))
        if cu_id in self.cu_status:
            self.cu_status[cu_id] = connected
            self._update_cu_indicator(cu_id, connected)

        state_str = "ONLINE" if connected else "OFFLINE"
        color = self.C_SUCCESS if connected else self.C_WARNING
        print(f"[{self.display_name}] [STAGE 6: CU-STATUS] ← {cu_id} status changed to {state_str}")
        self.status_msg_lbl.config(text=f"[STAGE 6: CU-STATUS] {cu_id} is now {state_str}", fg=color)

    def _update_cu_indicator(self, cu_id, connected):
        badge = self.cu_indicators.get(cu_id)
        if not badge:
            return
        if connected:
            badge.config(
                text=f"● {cu_id}: ONLINE",
                bg="#064E3B",
                fg="#6EE7B7",
            )
        else:
            badge.config(
                text=f"○ {cu_id}: OFF",
                bg="#1E293B",
                fg="#64748B",
            )

    # ── Server Networking Loop ───────────────────────────────────────────────

    def server_loop(self):
        try:
            server = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            self.server_socket = server
            server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            server.bind((self.host, self.port))
            server.listen(5)
            server.settimeout(1.0)
            print(f"[{self.display_name}] [STAGE 6: LISTEN] Server active on {self.host}:{self.port} (waiting for Master to connect)...")
            self.events.put(("status", f"LISTENING ON {self.host}:{self.port}", self.C_WARNING))
        except OSError as exc:
            print(f"[{self.display_name}] [STAGE 6: ERROR] ✗ Port bind failed on {self.host}:{self.port}: {exc}")
            self.events.put(("status", f"PORT BIND FAILED: {exc}", self.C_DANGER))
            return

        while not self.stop_event.is_set():
            try:
                client, address = server.accept()
                self.client_socket = client
                print(f"[{self.display_name}] [STAGE 6: CONNECT] ✓ Master connected from {address[0]}:{address[1]}")
                self.events.put((
                    "status",
                    f"● MASTER CONNECTED: {address[0]}:{address[1]}",
                    self.C_SUCCESS,
                ))
                threading.Thread(
                    target=self.receive_messages, args=(client, address), daemon=True
                ).start()
            except socket.timeout:
                continue
            except OSError:
                break

    def receive_messages(self, client, address):
        buffer = b""
        try:
            while not self.stop_event.is_set():
                chunk = client.recv(4096)
                if not chunk:
                    break
                buffer += chunk
                while b"\n" in buffer:
                    raw, buffer = buffer.split(b"\n", 1)
                    line = raw.decode("utf-8", errors="replace").strip()
                    if line:
                        print(f"[{self.display_name}] [STAGE 7: RECV] ← Incoming packet from Master ({len(line)} bytes)")
                        self.events.put(("message", line))
        except OSError as exc:
            if not self.stop_event.is_set():
                print(f"[{self.display_name}] [STAGE 6: ERROR] Socket error from {address[0]}:{address[1]}: {exc}")
                self.events.put(("status", f"SOCKET ERROR: {exc}", self.C_DANGER))
        finally:
            try:
                client.close()
            except OSError:
                pass
            if self.client_socket is client:
                self.client_socket = None
            if not self.stop_event.is_set():
                print(f"[{self.display_name}] [STAGE 6: DISCONNECT] Master disconnected. Listening on {self.host}:{self.port}...")
                self.events.put((
                    "status",
                    f"○ MASTER DISCONNECTED — Waiting for reconnect: {self.host}:{self.port}",
                    self.C_WARNING,
                ))

    def process_events(self):
        try:
            while True:
                event = self.events.get_nowait()
                if event[0] == "status":
                    _, text, color = event
                    bg_color = "#064E3B" if color == self.C_SUCCESS else ("#451A03" if color == self.C_WARNING else "#450A0A")
                    self.master_status_lbl.config(text=text, fg=color, bg=bg_color)
                elif event[0] == "message":
                    self.handle_incoming_message(event[1])
        except queue.Empty:
            pass

        if not self.stop_event.is_set():
            self.root.after(100, self.process_events)

    def close(self):
        self.stop_event.set()
        for sock in (self.client_socket, self.server_socket):
            if sock:
                try:
                    sock.shutdown(socket.SHUT_RDWR)
                except OSError:
                    pass
                try:
                    sock.close()
                except OSError:
                    pass
        self.root.destroy()


def main():
    app = tk.Tk()
    app.withdraw()

    positions = ["+40+40", "+80+80"]
    for i, (display_name, host, port, assigned_cus) in enumerate(DISPLAY_CONFIG):
        window = tk.Toplevel(app)
        window.geometry(f"1080x700{positions[i % len(positions)]}")
        DisplayWindow(window, display_name, host, port, assigned_cus)

    app.mainloop()


if __name__ == "__main__":
    main()
