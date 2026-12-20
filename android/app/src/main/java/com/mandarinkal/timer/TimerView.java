package com.mandarinkal.timer;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.util.AttributeSet;
import android.util.TypedValue;
import android.view.View;

/** Круговой циферблат: кольцо прогресса, время и подпись статуса. */
public class TimerView extends View {
    private float progress = 0f;
    private String timeText = "05:00";
    private String statusText = "Перерыв на 5 мин";
    private int accent = 0xFFFF9F0A;

    private final Paint trackPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint arcPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint timePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint statusPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final RectF oval = new RectF();

    public TimerView(Context context) {
        super(context);
        init();
    }

    public TimerView(Context context, AttributeSet attrs) {
        super(context, attrs);
        init();
    }

    private void init() {
        float stroke = dp(11);
        trackPaint.setStyle(Paint.Style.STROKE);
        trackPaint.setStrokeWidth(stroke);
        trackPaint.setColor(Color.argb(26, 255, 255, 255)); // белый 10%

        arcPaint.setStyle(Paint.Style.STROKE);
        arcPaint.setStrokeWidth(stroke);
        arcPaint.setStrokeCap(Paint.Cap.ROUND);

        timePaint.setColor(Color.WHITE);
        timePaint.setTextAlign(Paint.Align.CENTER);
        timePaint.setTypeface(Typeface.create("sans-serif", Typeface.BOLD));
        timePaint.setTextSize(sp(48));

        statusPaint.setColor(Color.argb(165, 255, 255, 255)); // белый 65%
        statusPaint.setTextAlign(Paint.Align.CENTER);
        statusPaint.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
        statusPaint.setTextSize(sp(13));

        setContentDescription(timeText + ", " + statusText);
    }

    private float dp(float v) {
        return TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, getResources().getDisplayMetrics());
    }

    private float sp(float v) {
        return TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, v, getResources().getDisplayMetrics());
    }

    public void setData(float progress, String time, String status, int accentColor) {
        boolean changed = Math.abs(this.progress - progress) > 0.0005f
                || !timeText.equals(time)
                || !statusText.equals(status)
                || accent != accentColor;
        this.progress = Math.max(0f, Math.min(1f, progress));
        this.timeText = time;
        this.statusText = status;
        this.accent = accentColor;
        if (changed) {
            setContentDescription(time + ", " + status);
            invalidate();
        }
    }

    @Override
    protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
        int w = MeasureSpec.getSize(widthMeasureSpec);
        int h = MeasureSpec.getSize(heightMeasureSpec);
        int modeW = MeasureSpec.getMode(widthMeasureSpec);
        int modeH = MeasureSpec.getMode(heightMeasureSpec);
        int size;
        if (modeW == MeasureSpec.UNSPECIFIED && modeH == MeasureSpec.UNSPECIFIED) {
            size = (int) dp(300);
        } else if (modeH == MeasureSpec.UNSPECIFIED) {
            size = w;
        } else if (modeW == MeasureSpec.UNSPECIFIED) {
            size = h;
        } else {
            size = Math.min(w, h);
        }
        size = Math.max(size, (int) dp(180));
        setMeasuredDimension(size, size);
    }

    @Override
    protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        float w = getWidth();
        float h = getHeight();
        float cx = w / 2f;
        float cy = h / 2f;
        float stroke = dp(11);
        float inset = stroke / 2f + dp(2);
        float radius = Math.min(w, h) / 2f - inset;
        oval.set(cx - radius, cy - radius, cx + radius, cy + radius);

        canvas.drawArc(oval, -90f, 360f, false, trackPaint);

        if (progress > 0f) {
            arcPaint.setColor(accent);
            canvas.drawArc(oval, -90f, 360f * progress, false, arcPaint);
        }

        float timeBaseline = cy + timePaint.getTextSize() * 0.10f;
        canvas.drawText(timeText, cx, timeBaseline, timePaint);
        canvas.drawText(statusText, cx, timeBaseline + dp(34), statusPaint);
    }
}
