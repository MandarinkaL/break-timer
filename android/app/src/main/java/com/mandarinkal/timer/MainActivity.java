package com.mandarinkal.timer;

import android.Manifest;
import android.app.Activity;
import android.app.AlarmManager;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.media.AudioAttributes;
import android.media.MediaPlayer;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

/** «Таймер» для Android: таймер перерыва, секундомер, звонок и уведомления. */
public class MainActivity extends Activity {
    public static volatile boolean visible = false;

    private static final String PREFS = "timer_prefs";
    private static final int[] PRESETS = {1, 2, 5, 30, 60};
    private static final int COL_ORANGE = 0xFFFF9F0A;
    private static final int COL_TEAL = 0xFF63D1C7;
    private static final int COL_CARD = 0xFF1F2433;
    private static final int NOTIFY_ID = 1001;

    private enum Mode { TIMER, STOPWATCH }
    private enum TState { IDLE, RUNNING, PAUSED, FINISHED }

    private SharedPreferences prefs;
    private Mode mode = Mode.TIMER;
    private TState tState = TState.IDLE;
    private int selectedMinutes = 5;
    private long remainingMs = 5 * 60_000L;
    private long endAtMs = 0;
    private boolean soundEnabled = true;

    private boolean swRunning = false;
    private long swBaseMs = 0;
    private long swStartElapsed = 0;
    private long elapsedMs = 0;

    private final Handler handler = new Handler(Looper.getMainLooper());
    private final SimpleDateFormat dateFmt =
            new SimpleDateFormat("d MMMM, EEEE, HH:mm", new Locale("ru"));

    private FrameLayout rootFrame;
    private TimerView dial;
    private TextView dateText;
    private TextView soundBtn;
    private TextView tabTimer, tabStopwatch;
    private LinearLayout presetsRow;
    private TextView resetBtn, primaryBtn;
    private FrameLayout overlayView;
    private TextView overlayBody;
    private final java.util.List<PresetHolder> presetHolders = new java.util.ArrayList<>();
    private MediaPlayer bellPlayer;

    private static class PresetHolder {
        int minutes;
        FrameLayout box;
        TextView num;
        TextView unit;
    }

    private final Runnable ticker = new Runnable() {
        @Override
        public void run() {
            tick();
            updateUi();
            handler.postDelayed(this, 200);
        }
    };

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        prefs = getSharedPreferences(PREFS, MODE_PRIVATE);

        Window win = getWindow();
        win.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        win.setStatusBarColor(0xFF1A2030);
        win.setNavigationBarColor(0xFF0E111A);

        buildUi();
        createNotificationChannels();
        restoreState();
        askNotificationPermission();

        updateUi();
    }

    private float dp(float v) {
        return TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, getResources().getDisplayMetrics());
    }

    private GradientDrawable roundBg(int color, float radiusDp) {
        GradientDrawable g = new GradientDrawable();
        g.setColor(color);
        g.setCornerRadius(dp(radiusDp));
        return g;
    }

    private GradientDrawable strokeBg(int fill, float radiusDp, int stroke, float strokeDp) {
        GradientDrawable g = roundBg(fill, radiusDp);
        g.setStroke(Math.max(1, (int) dp(strokeDp)), stroke);
        return g;
    }

    private TextView makeText(String text, float sizeSp, int color, int style) {
        TextView t = new TextView(this);
        t.setText(text);
        t.setTextSize(sizeSp);
        t.setTextColor(color);
        t.setTypeface(Typeface.create("sans-serif", style));
        t.setIncludeFontPadding(false);
        return t;
    }

    private static int alpha(int color, int a) {
        return Color.argb(a, Color.red(color), Color.green(color), Color.blue(color));
    }

    // ------------------------------------------------------------------ UI

    private void buildUi() {
        rootFrame = new FrameLayout(this);
        GradientDrawable bg = new GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                new int[]{0xFF242B3D, 0xFF0E111A});
        rootFrame.setBackground(bg);

        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        int padH = (int) dp(22);
        col.setPadding(padH, (int) dp(10), padH, (int) dp(14));
        rootFrame.addView(col, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));

        // Android 15 (targetSdk 35) рисует под системными панелями — добавляем отступы.
        final int basePadH = padH, basePadTop = (int) dp(10), basePadBottom = (int) dp(14);
        rootFrame.setOnApplyWindowInsetsListener(new View.OnApplyWindowInsetsListener() {
            @Override
            public android.view.WindowInsets onApplyWindowInsets(View v, android.view.WindowInsets insets) {
                int l, t, r, b;
                if (Build.VERSION.SDK_INT >= 30) {
                    android.graphics.Insets bars = insets.getInsets(
                            android.view.WindowInsets.Type.systemBars()
                                    | android.view.WindowInsets.Type.displayCutout());
                    l = bars.left; t = bars.top; r = bars.right; b = bars.bottom;
                } else {
                    l = insets.getSystemWindowInsetLeft();
                    t = insets.getSystemWindowInsetTop();
                    r = insets.getSystemWindowInsetRight();
                    b = insets.getSystemWindowInsetBottom();
                }
                col.setPadding(basePadH + l, basePadTop + t, basePadH + r, basePadBottom + b);
                return insets;
            }
        });

        // --- шапка ---
        LinearLayout header = new LinearLayout(this);
        header.setOrientation(LinearLayout.HORIZONTAL);
        header.setGravity(Gravity.TOP);

        LinearLayout headerLeft = new LinearLayout(this);
        headerLeft.setOrientation(LinearLayout.VERTICAL);

        TextView title = makeText("ТАЙМЕР · СЕКУНДОМЕР · ЧАСЫ", 11, COL_TEAL, Typeface.BOLD);
        title.setLetterSpacing(0.12f);
        title.setSingleLine(true);
        title.setEllipsize(android.text.TextUtils.TruncateAt.END);
        headerLeft.addView(title);

        dateText = makeText("", 13, alpha(Color.WHITE, 160), Typeface.NORMAL);
        dateText.setPadding(0, (int) dp(4), 0, 0);
        headerLeft.addView(dateText);

        header.addView(headerLeft, new LinearLayout.LayoutParams(
                0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));

        soundBtn = makeText("🔊", 17, COL_TEAL, Typeface.NORMAL);
        soundBtn.setGravity(Gravity.CENTER);
        soundBtn.setBackground(strokeBg(alpha(Color.WHITE, 20), 99, alpha(Color.WHITE, 22), 1));
        soundBtn.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                soundEnabled = !soundEnabled;
                if (!soundEnabled) stopBell();
                prefs.edit().putBoolean("sound", soundEnabled).apply();
                updateUi();
            }
        });
        header.addView(soundBtn, new LinearLayout.LayoutParams((int) dp(38), (int) dp(38)));

        col.addView(header, new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));

        // --- переключатель режимов ---
        LinearLayout picker = new LinearLayout(this);
        picker.setOrientation(LinearLayout.HORIZONTAL);
        picker.setPadding((int) dp(4), (int) dp(4), (int) dp(4), (int) dp(4));
        picker.setBackground(strokeBg(alpha(Color.WHITE, 15), 99, alpha(Color.WHITE, 18), 1));

        tabTimer = makeTab("Таймер");
        tabStopwatch = makeTab("Секундомер");
        picker.addView(tabTimer, new LinearLayout.LayoutParams(
                0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
        picker.addView(tabStopwatch, new LinearLayout.LayoutParams(
                0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));

        LinearLayout.LayoutParams pickLp = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        pickLp.topMargin = (int) dp(14);
        col.addView(picker, pickLp);

        // --- циферблат ---
        FrameLayout dialBox = new FrameLayout(this);
        dial = new TimerView(this);
        FrameLayout.LayoutParams dialLp = new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT);
        dialLp.gravity = Gravity.CENTER;
        dialBox.addView(dial, dialLp);

        LinearLayout.LayoutParams dialBoxLp = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f);
        dialBoxLp.topMargin = (int) dp(8);
        col.addView(dialBox, dialBoxLp);

        // --- пресеты ---
        presetsRow = new LinearLayout(this);
        presetsRow.setOrientation(LinearLayout.HORIZONTAL);
        presetsRow.setGravity(Gravity.CENTER);
        for (int i = 0; i < PRESETS.length; i++) {
            final int minutes = PRESETS[i];
            FrameLayout box = new FrameLayout(this);
            box.setClickable(true);
            box.setFocusable(true);
            box.setContentDescription(minutes + " мин");
            LinearLayout inner = new LinearLayout(this);
            inner.setOrientation(LinearLayout.VERTICAL);
            inner.setGravity(Gravity.CENTER);
            inner.setPadding(0, (int) dp(8), 0, (int) dp(8));
            TextView num = makeText(String.valueOf(minutes), 16, alpha(Color.WHITE, 230), Typeface.BOLD);
            num.setGravity(Gravity.CENTER);
            TextView unit = makeText("мин", 10, alpha(Color.WHITE, 230), Typeface.NORMAL);
            unit.setGravity(Gravity.CENTER);
            unit.setAlpha(0.7f);
            inner.addView(num);
            inner.addView(unit);
            box.addView(inner, new FrameLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER));
            box.setOnClickListener(new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    startTimer(minutes);
                }
            });
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                    0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f);
            lp.leftMargin = i == 0 ? 0 : (int) dp(3.5f);
            lp.rightMargin = i == PRESETS.length - 1 ? 0 : (int) dp(3.5f);
            presetsRow.addView(box, lp);
            PresetHolder h = new PresetHolder();
            h.minutes = minutes;
            h.box = box;
            h.num = num;
            h.unit = unit;
            presetHolders.add(h);
        }
        LinearLayout.LayoutParams presetsLp = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        presetsLp.bottomMargin = (int) dp(16);
        col.addView(presetsRow, presetsLp);

        // --- кнопки управления ---
        LinearLayout controls = new LinearLayout(this);
        controls.setOrientation(LinearLayout.HORIZONTAL);
        controls.setGravity(Gravity.CENTER_VERTICAL);

        resetBtn = makeText("↺", 22, alpha(Color.WHITE, 230), Typeface.NORMAL);
        resetBtn.setGravity(Gravity.CENTER);
        resetBtn.setBackground(strokeBg(alpha(Color.WHITE, 20), 99, alpha(Color.WHITE, 24), 1));
        resetBtn.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                if (mode == Mode.TIMER) resetTimer();
                else resetStopwatch();
            }
        });
        controls.addView(resetBtn, new LinearLayout.LayoutParams((int) dp(58), (int) dp(58)));

        primaryBtn = makeText("Старт", 17, alpha(Color.BLACK, 225), Typeface.BOLD);
        primaryBtn.setGravity(Gravity.CENTER);
        primaryBtn.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                primaryAction();
            }
        });
        LinearLayout.LayoutParams primLp = new LinearLayout.LayoutParams(
                0, (int) dp(58), 1f);
        primLp.leftMargin = (int) dp(12);
        controls.addView(primaryBtn, primLp);

        col.addView(controls, new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));

        setContentView(rootFrame);
    }

    private TextView makeTab(String label) {
        TextView tab = makeText(label, 14, alpha(Color.WHITE, 140), Typeface.BOLD);
        tab.setGravity(Gravity.CENTER);
        tab.setPadding(0, (int) dp(9), 0, (int) dp(9));
        tab.setClickable(true);
        tab.setFocusable(true);
        tab.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                setMode(tab == tabTimer ? Mode.TIMER : Mode.STOPWATCH);
            }
        });
        return tab;
    }

    // ------------------------------------------------------------- overlay

    private void buildOverlay() {
        if (overlayView != null) return;
        final FrameLayout overlay = new FrameLayout(this);
        overlay.setBackgroundColor(Color.argb(158, 0, 0, 0)); // чёрный 62%
        overlay.setClickable(true);

        LinearLayout card = new LinearLayout(this);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setGravity(Gravity.CENTER_HORIZONTAL);
        card.setPadding((int) dp(22), (int) dp(26), (int) dp(22), (int) dp(22));
        card.setBackground(strokeBg(COL_CARD, 24, alpha(Color.WHITE, 26), 1));

        FrameLayout iconWrap = new FrameLayout(this);
        iconWrap.setBackground(roundBg(alpha(COL_ORANGE, 41), 99));
        TextView icon = makeText("⏱", 30, COL_ORANGE, Typeface.NORMAL);
        icon.setGravity(Gravity.CENTER);
        iconWrap.addView(icon, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER));
        LinearLayout.LayoutParams iconLp = new LinearLayout.LayoutParams((int) dp(74), (int) dp(74));
        card.addView(iconWrap, iconLp);

        TextView title = makeText("Пора сделать перерыв", 23, Color.WHITE, Typeface.BOLD);
        title.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams titleLp = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        titleLp.topMargin = (int) dp(18);
        card.addView(title, titleLp);

        overlayBody = makeText("", 15, alpha(Color.WHITE, 184), Typeface.NORMAL);
        overlayBody.setGravity(Gravity.CENTER);
        overlayBody.setLineSpacing(dp(4), 1f);
        LinearLayout.LayoutParams bodyLp = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        bodyLp.topMargin = (int) dp(10);
        bodyLp.bottomMargin = (int) dp(22);
        card.addView(overlayBody, bodyLp);

        LinearLayout buttons = new LinearLayout(this);
        buttons.setOrientation(LinearLayout.HORIZONTAL);

        TextView done = makeText("Готово", 16, alpha(Color.WHITE, 240), Typeface.BOLD);
        done.setGravity(Gravity.CENTER);
        done.setBackground(strokeBg(alpha(Color.WHITE, 26), 16, alpha(Color.WHITE, 26), 1));
        done.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                dismissBreak();
            }
        });
        LinearLayout.LayoutParams doneLp = new LinearLayout.LayoutParams(0, (int) dp(52), 1f);
        doneLp.rightMargin = (int) dp(10);
        buttons.addView(done, doneLp);

        TextView again = makeText("Ещё раз", 16, alpha(Color.BLACK, 225), Typeface.BOLD);
        again.setGravity(Gravity.CENTER);
        again.setBackground(roundBg(COL_ORANGE, 16));
        again.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                repeatBreak();
            }
        });
        buttons.addView(again, new LinearLayout.LayoutParams(0, (int) dp(52), 1f));

        card.addView(buttons, new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));

        FrameLayout.LayoutParams cardLp = new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        cardLp.gravity = Gravity.CENTER;
        cardLp.leftMargin = (int) dp(24);
        cardLp.rightMargin = (int) dp(24);
        overlay.addView(card, cardLp);

        overlayView = overlay;
    }

    private void showBreakOverlay() {
        buildOverlay();
        overlayBody.setText("Таймер на " + selectedMinutes + " мин закончился.\n"
                + "Встань, разомнись и дай глазам отдохнуть.");
        if (overlayView.getParent() == null) {
            rootFrame.addView(overlayView, new FrameLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        }
        overlayView.bringToFront();
    }

    private void hideBreakOverlay() {
        if (overlayView != null && overlayView.getParent() != null) {
            rootFrame.removeView(overlayView);
        }
    }

    // --------------------------------------------------------- timer logic

    private void setMode(Mode m) {
        mode = m;
        updateUi();
    }

    private void startTimer(int minutes) {
        if (minutes > 0) {
            selectedMinutes = minutes;
            prefs.edit().putInt("minutes", minutes).apply();
        }
        stopBell();
        cancelNotification();
        hideBreakOverlay();
        long total = selectedMinutes * 60_000L;
        remainingMs = total;
        endAtMs = System.currentTimeMillis() + total;
        tState = TState.RUNNING;
        scheduleAlarm();
        saveState();
        updateUi();
    }

    private void pauseTimer() {
        if (tState != TState.RUNNING) return;
        remainingMs = Math.max(0, endAtMs - System.currentTimeMillis());
        endAtMs = 0;
        tState = TState.PAUSED;
        cancelAlarm();
        saveState();
        updateUi();
    }

    private void resumeTimer() {
        if (tState != TState.PAUSED || remainingMs <= 0) return;
        endAtMs = System.currentTimeMillis() + remainingMs;
        tState = TState.RUNNING;
        scheduleAlarm();
        saveState();
        updateUi();
    }

    private void resetTimer() {
        endAtMs = 0;
        tState = TState.IDLE;
        remainingMs = selectedMinutes * 60_000L;
        hideBreakOverlay();
        cancelAlarm();
        cancelNotification();
        stopBell();
        saveState();
        updateUi();
    }

    private void dismissBreak() {
        resetTimer();
    }

    private void repeatBreak() {
        startTimer(0);
    }

    private void finishTimer() {
        endAtMs = 0;
        remainingMs = 0;
        tState = TState.FINISHED;
        cancelAlarm();
        cancelNotification();
        showBreakOverlay();
        playBell();
        vibrate();
        saveState();
        updateUi();
    }

    private void toggleStopwatch() {
        if (swRunning) pauseStopwatch();
        else startStopwatch();
    }

    private void startStopwatch() {
        swBaseMs = elapsedMs;
        swStartElapsed = SystemClock.elapsedRealtime();
        swRunning = true;
    }

    private void pauseStopwatch() {
        if (swRunning) {
            elapsedMs = swBaseMs + (SystemClock.elapsedRealtime() - swStartElapsed);
        }
        swRunning = false;
    }

    private void resetStopwatch() {
        swRunning = false;
        swBaseMs = 0;
        swStartElapsed = 0;
        elapsedMs = 0;
        updateUi();
    }

    private void primaryAction() {
        if (mode == Mode.TIMER) {
            switch (tState) {
                case IDLE:
                case FINISHED:
                    startTimer(0);
                    break;
                case RUNNING:
                    pauseTimer();
                    break;
                case PAUSED:
                    resumeTimer();
                    break;
            }
        } else {
            toggleStopwatch();
        }
    }

    private void tick() {
        long now = System.currentTimeMillis();
        if (tState == TState.RUNNING) {
            long left = endAtMs - now;
            if (left <= 0) {
                finishTimer();
            } else {
                remainingMs = left;
            }
        }
        if (swRunning) {
            elapsedMs = swBaseMs + (SystemClock.elapsedRealtime() - swStartElapsed);
        }
    }

    private void updateUi() {
        dateText.setText(dateFmt.format(new Date()));

        // вкладки
        boolean timerMode = mode == Mode.TIMER;
        tabTimer.setTextColor(timerMode ? Color.WHITE : alpha(Color.WHITE, 140));
        tabStopwatch.setTextColor(!timerMode ? Color.WHITE : alpha(Color.WHITE, 140));
        tabTimer.setBackground(timerMode ? roundBg(alpha(Color.WHITE, 36), 99) : null);
        tabStopwatch.setBackground(!timerMode ? roundBg(alpha(Color.WHITE, 36), 99) : null);

        // звук
        soundBtn.setText(soundEnabled ? "🔊" : "🔇");
        soundBtn.setTextColor(soundEnabled ? COL_TEAL : alpha(Color.WHITE, 130));
        soundBtn.setContentDescription(soundEnabled ? "Звук включён" : "Звук выключен");

        // пресеты
        presetsRow.setVisibility(timerMode ? View.VISIBLE : View.GONE);
        for (PresetHolder h : presetHolders) {
            boolean sel = h.minutes == selectedMinutes;
            h.box.setBackground(sel
                    ? roundBg(COL_ORANGE, 14)
                    : strokeBg(alpha(Color.WHITE, 20), 14, alpha(Color.WHITE, 20), 1));
            int col = sel ? alpha(Color.BLACK, 225) : alpha(Color.WHITE, 225);
            h.num.setTextColor(col);
            h.unit.setTextColor(col);
        }

        // циферблат
        double progress;
        String time;
        String status;
        int accent;
        if (timerMode) {
            long total = selectedMinutes * 60_000L;
            if (tState == TState.FINISHED) {
                progress = 1.0;
                status = "Пора отдохнуть";
                accent = COL_TEAL;
            } else if (tState == TState.IDLE) {
                progress = 0.0;
                status = "Перерыв на " + selectedMinutes + " мин";
                accent = COL_ORANGE;
            } else {
                progress = total > 0 ? 1.0 - (double) remainingMs / (double) total : 0.0;
                progress = Math.max(0.0, Math.min(1.0, progress));
                status = tState == TState.RUNNING ? "Перерыв через" : "Пауза";
                accent = COL_ORANGE;
            }
            time = formatTime((long) Math.ceil(Math.max(0, remainingMs) / 1000.0));
        } else {
            progress = (elapsedMs % 60_000L) / 60_000.0;
            time = formatTime(elapsedMs / 1000L);
            if (swRunning) status = "Идёт отсчёт";
            else if (elapsedMs > 0) status = "Пауза";
            else status = "Готов";
            accent = COL_TEAL;
        }
        dial.setData((float) progress, time, status, accent);

        // кнопки
        boolean resetEnabled;
        String primaryLabel;
        int primaryColor;
        if (timerMode) {
            resetEnabled = tState != TState.IDLE;
            switch (tState) {
                case IDLE: primaryLabel = "Старт"; break;
                case RUNNING: primaryLabel = "Пауза"; break;
                case PAUSED: primaryLabel = "Продолжить"; break;
                default: primaryLabel = "Ещё раз"; break;
            }
            primaryColor = COL_ORANGE;
        } else {
            resetEnabled = elapsedMs > 0 || swRunning;
            primaryLabel = swRunning ? "Пауза" : (elapsedMs > 0 ? "Продолжить" : "Старт");
            primaryColor = COL_TEAL;
        }
        resetBtn.setEnabled(resetEnabled);
        resetBtn.setAlpha(resetEnabled ? 1f : 0.35f);
        primaryBtn.setText(primaryLabel);
        primaryBtn.setBackground(roundBg(primaryColor, 20));
    }

    private static String formatTime(long totalSeconds) {
        if (totalSeconds < 0) totalSeconds = 0;
        long h = totalSeconds / 3600;
        long m = (totalSeconds % 3600) / 60;
        long s = totalSeconds % 60;
        if (h > 0) {
            return String.format(Locale.US, "%d:%02d:%02d", h, m, s);
        }
        return String.format(Locale.US, "%02d:%02d", m, s);
    }

    // ----------------------------------------------------- sound, vibration

    private void playBell() {
        if (!soundEnabled) return;
        stopBell();
        try {
            bellPlayer = MediaPlayer.create(this, R.raw.bell);
            if (bellPlayer != null) {
                bellPlayer.setOnCompletionListener(new MediaPlayer.OnCompletionListener() {
                    @Override
                    public void onCompletion(MediaPlayer mp) {
                        mp.release();
                        if (bellPlayer == mp) bellPlayer = null;
                    }
                });
                bellPlayer.start();
            }
        } catch (Exception ignored) {
        }
    }

    private void stopBell() {
        if (bellPlayer != null) {
            try {
                if (bellPlayer.isPlaying()) bellPlayer.stop();
                bellPlayer.release();
            } catch (Exception ignored) {
            }
            bellPlayer = null;
        }
    }

    private void vibrate() {
        try {
            Vibrator v = (Vibrator) getSystemService(Context.VIBRATOR_SERVICE);
            if (v != null && v.hasVibrator()) {
                if (Build.VERSION.SDK_INT >= 26) {
                    v.vibrate(VibrationEffect.createOneShot(220, VibrationEffect.DEFAULT_AMPLITUDE));
                } else {
                    v.vibrate(220);
                }
            }
        } catch (Exception ignored) {
        }
    }

    // ---------------------------------------------------- notifications/alarm

    private void createNotificationChannels() {
        if (Build.VERSION.SDK_INT < 26) return;
        NotificationManager nm = getSystemService(NotificationManager.class);
        if (nm == null) return;
        AudioAttributes attrs = new AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build();
        Uri bellUri = Uri.parse("android.resource://" + getPackageName() + "/" + R.raw.bell);

        NotificationChannel loud = new NotificationChannel(
                "break_timer", "Таймер: перерыв", NotificationManager.IMPORTANCE_HIGH);
        loud.setSound(bellUri, attrs);
        loud.enableVibration(true);
        loud.setDescription("Звонок и уведомление, когда таймер перерыва закончился");
        nm.createNotificationChannel(loud);

        NotificationChannel silent = new NotificationChannel(
                "break_timer_silent", "Таймер: без звука", NotificationManager.IMPORTANCE_HIGH);
        silent.setSound(null, null);
        silent.enableVibration(false);
        nm.createNotificationChannel(silent);
    }

    private void askNotificationPermission() {
        if (Build.VERSION.SDK_INT >= 33
                && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, 1);
        }
    }

    private PendingIntent alarmIntent() {
        Intent i = new Intent(this, TimerAlarmReceiver.class);
        int flags = PendingIntent.FLAG_UPDATE_CURRENT;
        if (Build.VERSION.SDK_INT >= 23) flags |= PendingIntent.FLAG_IMMUTABLE;
        return PendingIntent.getBroadcast(this, 0, i, flags);
    }

    private void scheduleAlarm() {
        try {
            AlarmManager am = getSystemService(AlarmManager.class);
            if (am == null) return;
            PendingIntent pi = alarmIntent();
            if (Build.VERSION.SDK_INT >= 31 && !am.canScheduleExactAlarms()) {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, endAtMs, pi);
            } else {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, endAtMs, pi);
            }
        } catch (Exception ignored) {
        }
    }

    private void cancelAlarm() {
        try {
            AlarmManager am = getSystemService(AlarmManager.class);
            if (am != null) am.cancel(alarmIntent());
        } catch (Exception ignored) {
        }
    }

    private void cancelNotification() {
        try {
            NotificationManager nm = getSystemService(NotificationManager.class);
            if (nm != null) nm.cancel(NOTIFY_ID);
        } catch (Exception ignored) {
        }
    }

    // ------------------------------------------------------------ persistence

    private void saveState() {
        prefs.edit()
                .putInt("minutes", selectedMinutes)
                .putBoolean("sound", soundEnabled)
                .putString("timer_state", tState.name().toLowerCase(Locale.US))
                .putLong("timer_end", endAtMs)
                .putLong("timer_remaining", remainingMs)
                .apply();
    }

    private void restoreState() {
        int saved = prefs.getInt("minutes", 5);
        boolean valid = false;
        for (int p : PRESETS) if (p == saved) valid = true;
        selectedMinutes = valid ? saved : 5;
        soundEnabled = prefs.getBoolean("sound", true);
        long total = selectedMinutes * 60_000L;
        String st = prefs.getString("timer_state", "idle");
        long savedEnd = prefs.getLong("timer_end", 0);
        long savedRem = prefs.getLong("timer_remaining", total);
        long now = System.currentTimeMillis();
        if ("running".equals(st) && savedEnd > 0) {
            tState = TState.RUNNING;
            endAtMs = savedEnd;
            remainingMs = Math.max(0, savedEnd - now);
            if (savedEnd > now) scheduleAlarm();
        } else if ("paused".equals(st) && savedRem > 0) {
            tState = TState.PAUSED;
            remainingMs = savedRem;
        } else if ("finished".equals(st)) {
            tState = TState.FINISHED;
            remainingMs = 0;
        } else {
            tState = TState.IDLE;
            remainingMs = total;
        }
    }

    // -------------------------------------------------------------- lifecycle

    @Override
    protected void onResume() {
        super.onResume();
        visible = true;
        cancelNotification();
        tick();
        if (tState == TState.FINISHED && overlayView == null) {
            showBreakOverlay();
        }
        handler.removeCallbacks(ticker);
        handler.post(ticker);
    }

    @Override
    protected void onPause() {
        super.onPause();
        visible = false;
        handler.removeCallbacks(ticker);
        saveState();
    }

    @Override
    protected void onDestroy() {
        super.onDestroy();
        handler.removeCallbacks(ticker);
        stopBell();
    }
}
