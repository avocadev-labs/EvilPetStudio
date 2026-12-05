#include "KnobView.h"
#include "GlassLed.h"
#include "Metal.h"
#include "PanelText.h"

namespace evp {
namespace {

constexpr float verticalPadding = 4.0f;
constexpr float spacing = 2.0f;
constexpr float endLabelHeight = 10.0f;
constexpr float valueLineHeight = 12.0f;
constexpr float valueLineWidth = 132.0f;
/// Points of trackpad scroll per step; a mouse-wheel notch is always one step.
constexpr float smoothScrollPerStep = 0.04f;

constexpr float angleFor(int value) {
    return juce::degreesToRadians(-135.0f + 270.0f * (float) value / 127.0f);
}

} // namespace

KnobView::KnobView(const KnobSlot& knobSlot, PanelActions& panelActions) : slot(knobSlot), actions(panelActions) {
    setRepaintsOnMouseActivity(false);
}

void KnobView::update(const KnobState& newState, bool isShift, int lfo, const Palette& newPalette) {
    state = newState;
    shift = isShift;
    lfoSelection = lfo;
    palette = &newPalette;
    repaint();
}

float KnobView::contentHeight() const {
    const float ends = slot.lowEnd != nullptr ? endLabelHeight + spacing : 0.0f;
    return 2 * verticalPadding + frameSize + spacing + ends + text::legendHeight + spacing + valueLineHeight;
}

juce::Point<float> KnobView::knobCentre() const {
    // Cells without end legends are centred in the row, as in the app's HStack.
    const float top = ((float) getHeight() - contentHeight()) / 2.0f;
    return {(float) getWidth() / 2.0f, top + verticalPadding + frameSize / 2.0f};
}

bool KnobView::hitTest(int x, int y) {
    return knobCentre().getDistanceFrom({(float) x, (float) y}) <= frameSize / 2.0f;
}

void KnobView::send(int value) {
    value = juce::jlimit(0, 127, value);
    if (value == lastSent || state.activeId.isEmpty())
        return;
    lastSent = value;
    actions.changeParameter(state.activeId, value);
}

void KnobView::setHover(bool isHovering) {
    hovering = isHovering;
    repaint();
}

void KnobView::mouseDown(const juce::MouseEvent&) {
    dragStart = state.position;
    lastSent = state.position;
}

void KnobView::mouseDrag(const juce::MouseEvent& event) {
    if (dragStart < 0)
        return;
    const float delta = -(float) event.getDistanceFromDragStartY() / (event.mods.isAltDown() ? 6.0f : 1.5f);
    send(dragStart + juce::roundToInt(delta));
}

void KnobView::mouseUp(const juce::MouseEvent&) { dragStart = -1; }

void KnobView::mouseDoubleClick(const juce::MouseEvent&) {
    if (state.activeId.isNotEmpty())
        actions.resetParameter(state.activeId);
}

void KnobView::mouseWheelMove(const juce::MouseEvent& event, const juce::MouseWheelDetails& wheel) {
    int steps = 0;
    if (wheel.isSmooth) {
        wheelAccumulator += wheel.deltaY;
        steps = (int) (wheelAccumulator / smoothScrollPerStep);
        wheelAccumulator -= (float) steps * smoothScrollPerStep;
    } else if (wheel.deltaY != 0.0f) {
        steps = wheel.deltaY > 0.0f ? 1 : -1;
    }
    if (steps == 0)
        return;
    lastSent = state.position;
    send(state.position + steps * (event.mods.isAltDown() ? 5 : 1));
}

void KnobView::paint(juce::Graphics& g) {
    const auto centre = knobCentre();
    paintKnob(g, centre);
    paintLed(g, centre);
    // Origin dot at the knob frame's lower right.
    g.setColour(theme::originColour(state.origin));
    g.fillEllipse(juce::Rectangle<float>(4.0f, 4.0f).withCentre(centre.translated(58.0f, 42.0f)));
    paintTexts(g, centre.y + frameSize / 2.0f + spacing);
}

void KnobView::paintKnob(juce::Graphics& g, juce::Point<float> centre) const {
    const auto& p = *palette;
    const float radius = diameter / 2.0f;
    // Printed scale: seven ticks from 7 to 5 o'clock.
    g.setColour(p.ink.withAlpha(0.85f));
    for (int index = 0; index < 7; ++index) {
        juce::Path tick;
        tick.addRoundedRectangle(-0.8f, -(radius + 10.0f), 1.6f, 6.0f, 0.8f);
        g.fillPath(tick, juce::AffineTransform::rotation(juce::degreesToRadians(-135.0f + 45.0f * (float) index))
                             .translated(centre));
    }
    // Contact shadow on the enclosure.
    juce::Path contact;
    contact.addEllipse(juce::Rectangle<float>(diameter * 0.98f, diameter * 0.9f).withCentre(centre.translated(1.5f, 4.0f)));
    leds::drawGlow(g, contact, juce::Colours::black.withAlpha(0.28f), 3.0f);

    // Dark knurled skirt with fine ridges.
    const auto skirt = juce::Rectangle<float>(diameter, diameter).withCentre(centre);
    g.setGradientFill(juce::ColourGradient(p.grip(0.2), centre.translated(radius * 0.56f, 0), p.grip(0.05),
                                           centre.translated(radius * 1.04f, 0), true));
    g.fillEllipse(skirt);
    metal::drawKnurl(g, centre, radius, 56, p.grip(0.42).withAlpha(0.55f), 0.9f);
    g.setColour(juce::Colours::black.withAlpha(0.7f));
    g.drawEllipse(skirt.reduced(0.5f), 1.0f);

    // Brushed aluminium cap: conic grain, soft top-left highlight, bevelled rim.
    const float capSize = diameter * 0.64f;
    const auto cap = juce::Rectangle<float>(capSize, capSize).withCentre(centre);
    juce::Path capPath;
    capPath.addEllipse(cap);
    leds::drawGlow(g, capPath, juce::Colours::black.withAlpha(0.35f), 1.5f, {0, 2});
    metal::fillAngular(g, cap, {p.metal(0.97), p.metal(0.66), p.metal(0.9), p.metal(0.6), p.metal(0.94), p.metal(0.68), p.metal(0.97)});
    g.setGradientFill(juce::ColourGradient(juce::Colours::white.withAlpha(0.6f), cap.getRelativePoint(0.32f, 0.28f),
                                           juce::Colours::white.withAlpha(0.0f),
                                           cap.getRelativePoint(0.32f, 0.28f).translated(diameter * 0.4f, 0), true));
    g.fillEllipse(cap);
    g.setGradientFill(juce::ColourGradient(juce::Colours::white.withAlpha(0.9f), cap.getCentreX(), cap.getY(),
                                           p.metal(0.35), cap.getCentreX(), cap.getBottom(), false));
    g.drawEllipse(cap.reduced(0.6f), 1.2f);

    // Pointer line engraved on the cap.
    juce::Path pointer;
    pointer.addRoundedRectangle(-1.3f, -diameter * 0.31f, 2.6f, diameter * 0.3f, 1.3f);
    g.setColour(p.ink);
    g.fillPath(pointer, juce::AffineTransform::rotation(angleFor(state.position)).translated(centre));

    if (hovering) {
        const auto accent = shift ? theme::ledRed : theme::ledBlue;
        g.setColour(accent.withAlpha(0.7f));
        g.drawEllipse(juce::Rectangle<float>(diameter + 4.0f, diameter + 4.0f).withCentre(centre), 2.0f);
    }
}

void KnobView::paintLed(juce::Graphics& g, juce::Point<float> centre) const {
    // At the knob frame's upper right (offset 22 / 4 from the frame's top-trailing corner).
    const auto at = centre.translated(frameSize / 2.0f + 22.0f - ledSize::knob / 2.0f,
                                      -frameSize / 2.0f + 4.0f + ledSize::knob / 2.0f);
    switch (state.led) {
        case LedKind::lfo:
            leds::drawLens(g, at, ledSize::knob, shift ? theme::ledRed : theme::lfoColour(lfoSelection), state.ledLevel, *palette);
            break;
        case LedKind::primary: leds::drawGlass(g, at, ledSize::knob, leds::GlassStyle::blue, *palette); break;
        case LedKind::secondary: leds::drawGlass(g, at, ledSize::knob, leds::GlassStyle::red, *palette); break;
        case LedKind::both: leds::drawGlass(g, at, ledSize::knob, leds::GlassStyle::dual, *palette); break;
        case LedKind::none: leds::drawLens(g, at, ledSize::knob, theme::ledBlue, 0.0f, *palette); break;
    }
}

void KnobView::paintTexts(juce::Graphics& g, float top) const {
    const auto& p = *palette;
    const float centreX = (float) getWidth() / 2.0f;
    if (slot.lowEnd != nullptr) {
        // Hidden, not removed, under SHIFT so the panel never moves under the cursor.
        if (!shift) {
            g.setFont(fonts::plain(8.0f, false, true));
            g.setColour(p.ink.withAlpha(0.75f));
            const auto ends = juce::Rectangle<float>(96.0f, endLabelHeight).withCentre({centreX, top + endLabelHeight / 2.0f});
            g.drawText(slot.lowEnd, ends, juce::Justification::centredLeft, false);
            g.drawText(slot.highEnd, ends, juce::Justification::centredRight, false);
        }
        top += endLabelHeight + spacing;
    }
    text::drawLegend(g, slot.primaryLabel, slot.shiftLabel, shift, centreX, top, p);
    top += text::legendHeight + spacing;

    // "59% /72%": the active value bold in ink, the other layer in its layer colour.
    auto bold = fonts::mono(10.0f, true);
    auto regular = fonts::mono(10.0f);
    const float gap = 6.0f;
    float activeWidth = text::width(bold, state.activeText);
    float otherWidth = text::width(regular, state.otherText);
    const float total = activeWidth + gap + otherWidth;
    float scale = total > valueLineWidth ? juce::jmax(0.6f, valueLineWidth / total) : 1.0f;
    bold.setHeight(10.0f * scale);
    regular.setHeight(10.0f * scale);
    activeWidth *= scale;
    otherWidth *= scale;
    const float left = centreX - (activeWidth + gap * scale + otherWidth) / 2.0f;
    const auto line = juce::Rectangle<float>(left, top, activeWidth + 1.0f, valueLineHeight);
    g.setColour(p.ink);
    g.setFont(bold);
    g.drawText(state.activeText, line, juce::Justification::centredLeft, false);
    g.setColour(p.printed(shift ? theme::ledBlue : theme::ledRed.withAlpha(0.85f)));
    g.setFont(regular);
    g.drawText(state.otherText, line.withX(left + activeWidth + gap * scale).withWidth(otherWidth + 1.0f),
               juce::Justification::centredLeft, false);
}

} // namespace evp
