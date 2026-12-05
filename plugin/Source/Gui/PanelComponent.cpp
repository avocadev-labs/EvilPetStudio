#include "PanelComponent.h"
#include "GlassLed.h"
#include "PanelText.h"

namespace evp {
namespace {

/// PanelGrid: the lower section sits on the same six columns as the knobs.
constexpr float inset = 22.0f;
constexpr float column = (PanelComponent::designWidth - 2 * inset) / 6.0f;
/// A printed rule between sections: 1 pt with 4 pt above and below.
constexpr float ruleSpace = 9.0f;
constexpr float dividerHeight = 120.0f;
constexpr float keySpacing = 14.0f;
constexpr float controlsTopPadding = 8.0f;
constexpr float logoHeight = 53.0f;
constexpr float lfoLedSpacing = 11.0f;
constexpr float cardSlotHeight = 35.0f;
constexpr float statusHeight = 18.0f;

float knobRowHeight(const juce::OwnedArray<KnobView>& knobs, int first) {
    float height = 0.0f;
    for (int i = first; i < first + 6; ++i)
        height = juce::jmax(height, knobs[i]->contentHeight());
    return height;
}

juce::String keySubtitle(int cc, const LevelKeyState& state) { return " CC" + juce::String(cc) + " " + state.mark; }

bool isDividerAfter(int slotId) {
    return std::find(dividerAfter.begin(), dividerAfter.end(), slotId) != dividerAfter.end();
}

/// The vertical layout of the lower section, derived once from the rows above.
struct Lower {
    float top;
    float functionBottom() const { return top + FunctionKeyView::totalHeight; }
    float oledTop() const { return functionBottom() + 4.0f + logoHeight + 3.0f; }
    float oledCentre() const { return oledTop() + OledView::height / 2.0f; }
};

Lower lowerSection(const juce::OwnedArray<KnobView>& knobs) {
    return {inset + knobRowHeight(knobs, 0) + ruleSpace + knobRowHeight(knobs, 6) + ruleSpace + controlsTopPadding};
}

} // namespace

PanelComponent::PanelComponent(PanelActions& panelActions)
    : actions(panelActions),
      record("RECORD", Keycap::Style::record, [this](bool down) { actions.pressKey(PanelKey::record, down); }),
      bypass("BYPASS", Keycap::Style::white, [this](bool down) { actions.pressKey(PanelKey::bypass, down); }),
      shift("SHIFT", Keycap::Style::white, [this](bool down) { actions.pressKey(PanelKey::shift, down); }),
      play("PLAY", Keycap::Style::white, [this](bool down) { actions.pressKey(PanelKey::play, down); }),
      clear("CLEAR/UP", "/init*", [](bool) { return true; },
            [this](PressKind kind) { actions.pressFunction(FunctionKey::clear, kind); }),
      random("RANDOM", "/r.mod*", [](bool) { return false; },
             [this](PressKind kind) { actions.pressFunction(FunctionKey::random, kind); }),
      lfoAssign("LFO ASSIGN", "/expr*", [](bool shiftAtPress) { return shiftAtPress; },
                [this](PressKind kind) { actions.pressFunction(FunctionKey::lfoAssign, kind); }),
      lfoSelect("LFO SELECT", "/clear*", [](bool shiftAtPress) { return shiftAtPress; },
                [this](PressKind kind) { actions.pressFunction(FunctionKey::lfoSelect, kind); }),
      oled([this] { actions.cycleOledMode(); }),
      encoder(panelActions) {
    for (const auto& slot : knobSlots)
        addAndMakeVisible(knobs.add(new KnobView(slot, actions)));
    for (auto* child : std::initializer_list<juce::Component*> {&record, &bypass, &shift, &play, &clear, &random,
                                                                  &lfoAssign, &lfoSelect, &oled, &encoder})
        addAndMakeVisible(child);
    setSize(designWidth, designHeight);
    setModel(model);
}

void PanelComponent::setModel(const PanelModel& newModel) {
    model = newModel;
    const auto& p = palette();
    for (size_t i = 0; i < knobSlots.size(); ++i)
        knobs[(int) i]->update(model.knobs[i], model.shift, model.lfoSelection, p);
    record.update(keySubtitle(69, model.record), theme::keyColour(model.record.indicator), p);
    bypass.update(keySubtitle(59, model.bypass), theme::keyColour(model.bypass.indicator), p);
    play.update(keySubtitle(58, model.play), theme::keyColour(model.play.indicator), p);
    shift.update("/*", model.shift ? std::optional<juce::Colour>(theme::ledRed) : std::nullopt, p);
    for (auto* key : {&clear, &random, &lfoAssign})
        key->update(model.shift, theme::ledPink, p);
    lfoSelect.update(model.shift, theme::lfoColour(model.lfoSelection), p);
    oled.update(model, p);
    encoder.update(model.program, p);
    repaint();
}

void PanelComponent::resized() {
    // Knob rows: six equal cells; the bottom row also gives up 1 pt per printed divider.
    float y = inset;
    for (int row = 0; row < 2; ++row) {
        const float height = knobRowHeight(knobs, row * 6);
        const float cellWidth = row == 0 ? column : (designWidth - 2 * inset - (float) dividerAfter.size()) / 6.0f;
        float x = inset;
        for (int i = row * 6; i < row * 6 + 6; ++i) {
            knobs[i]->setBounds(juce::Rectangle<float>(x, y, cellWidth, height).toNearestInt());
            x += cellWidth + (isDividerAfter(knobSlots[(size_t) i].id) ? 1.0f : 0.0f);
        }
        y += height + ruleSpace;
    }

    const auto lower = lowerSection(knobs);
    const auto keyAt = [](float centreX, float top) {
        return juce::Rectangle<float>(column, Keycap::totalHeight).withCentre({centreX, top + Keycap::totalHeight / 2.0f}).toNearestInt();
    };
    const float leftCentre = inset + column / 2.0f, rightCentre = inset + 5.5f * column;
    record.setBounds(keyAt(leftCentre, lower.top));
    bypass.setBounds(keyAt(leftCentre, lower.top + Keycap::totalHeight + keySpacing));
    shift.setBounds(keyAt(rightCentre, lower.top));
    play.setBounds(keyAt(rightCentre, lower.top + Keycap::totalHeight + keySpacing + cardSlotHeight + keySpacing));

    float x = inset + column;
    for (auto* key : {&clear, &random, &lfoAssign, &lfoSelect}) {
        key->setBounds(juce::Rectangle<float>(x, lower.top, column, FunctionKeyView::totalHeight).toNearestInt());
        x += column;
    }

    // The OLED starts at the CLEAR/UP cap's left edge; the encoder's right edge is on LFO SELECT's centre.
    const float oledLeft = inset + column + (column - FunctionKeyView::capSize) / 2.0f;
    oled.setBounds(juce::Rectangle<float>(oledLeft, lower.oledTop(), OledView::width, OledView::height).toNearestInt());
    const float encoderRight = inset + 4.5f * column;
    encoder.setBounds(juce::Rectangle<float>(encoderRight - EncoderView::totalWidth, lower.oledCentre() - EncoderView::knobFrame / 2.0f,
                                             EncoderView::totalWidth, EncoderView::totalHeight).toNearestInt());
}

void PanelComponent::paint(juce::Graphics& g) {
    const auto& p = palette();
    const auto bounds = getLocalBounds().toFloat();
    juce::Path enclosure;
    enclosure.addRoundedRectangle(bounds, 14.0f);
    g.setGradientFill(juce::ColourGradient(p.enclosure, 0, 0, p.enclosureEdge, 0, bounds.getBottom(), false));
    g.fillPath(enclosure);

    // Rules under each knob row, and the bottom row's section dividers.
    g.setColour(p.ink.withAlpha(0.6f));
    for (int row = 0; row < 2; ++row) {
        const auto cells = knobs[row * 6 + 5]->getBounds().toFloat();
        g.fillRect(inset, cells.getBottom() + 4.0f, designWidth - 2 * inset, 1.0f);
    }
    for (size_t i = 6; i < knobSlots.size(); ++i)
        if (isDividerAfter(knobSlots[i].id)) {
            const auto cell = knobs[(int) i]->getBounds().toFloat();
            g.fillRect(cell.getRight(), cell.getCentreY() - dividerHeight / 2.0f, 1.0f, dividerHeight);
        }

    // The thin line joining the four function keys, cap centre to cap centre.
    g.setColour(p.ink.withAlpha(0.7f));
    const auto first = clear.getBounds().toFloat().getTopLeft() + clear.capCentre();
    const auto last = lfoSelect.getBounds().toFloat().getTopLeft() + lfoSelect.capCentre();
    g.fillRect(first.x, first.y, last.x - first.x, 1.0f);

    paintLfoSelectLeds(g);
    paintDisplayLegends(g);
    paintCardSlot(g);
    paintResync(g);
    paintBottomMargin(g);
}

juce::Point<float> PanelComponent::lfoLedCentre(int lfo) const {
    const float centreX = (float) lfoSelect.getBounds().getCentreX();
    const float y = (float) lfoSelect.getBottom() + 4.0f + ledSize::lfoSelect / 2.0f;
    return {centreX + (float) (lfo - 2) * (ledSize::lfoSelect + lfoLedSpacing), y};
}

void PanelComponent::paintLfoSelectLeds(juce::Graphics& g) const {
    const auto& p = palette();
    const auto middle = lfoLedCentre(2);
    g.setColour(p.ink.withAlpha(0.7f));
    const float lineWidth = 3 * ledSize::lfoSelect + 2 * lfoLedSpacing;
    g.fillRect(middle.x - lineWidth / 2.0f, middle.y - 0.5f, lineWidth, 1.0f);
    for (int lfo = 1; lfo <= 3; ++lfo)
        leds::drawLens(g, lfoLedCentre(lfo), ledSize::lfoSelect, theme::lfoColour(lfo),
                       model.lfoSelection == lfo ? 1.0f : 0.05f, p, true);
    g.setFont(fonts::mono(8.0f));
    g.setColour(p.ink.withAlpha(0.7f));
    const auto petText = model.hardwareLfoSeen > 0 ? "PET: LFO " + juce::String(model.hardwareLfoSeen) : juce::String("PET: ?");
    g.drawText(petText, juce::Rectangle<float>(120.0f, 10.0f).withCentre(middle.translated(0.0f, ledSize::lfoSelect / 2.0f + 9.0f)),
               juce::Justification::centred, false);
}

void PanelComponent::paintDisplayLegends(juce::Graphics& g) const {
    const auto& p = palette();
    const auto screen = oled.getBounds().toFloat();
    g.setColour(p.ink);
    g.setFont(juce::Font(juce::FontOptions("Avenir Next Condensed", "Heavy", 44.0f)));
    g.drawText("EVIL PET", juce::Rectangle<float>(screen.getX(), screen.getY() - 3.0f - logoHeight, 300.0f, logoHeight),
               juce::Justification::bottomLeft, false);
    g.setColour(p.ink.withAlpha(0.75f));
    g.setFont(fonts::plain(8.0f, true));
    g.drawText("G R A N U L A R    P R O C E S S O R", screen.withY(screen.getBottom() + 3.0f).withHeight(10.0f),
               juce::Justification::centred, false);
}

void PanelComponent::paintCardSlot(juce::Graphics& g) const {
    const auto& p = palette();
    const bool inserted = model.cardState == "CARD CONNECTED";
    const bool choosing = model.cardState == "CHOOSE CARD";
    const float centreX = inset + 5.5f * column;
    const float top = (float) shift.getBottom() + keySpacing;
    // Slot body (60 × 11) with its silver lip, then the square mark and the LED.
    const auto body = juce::Rectangle<float>(centreX - 42.0f, top, 60.0f, 11.0f);
    g.setGradientFill(juce::ColourGradient(juce::Colour::greyLevel(0.16f), body.getTopLeft(), juce::Colour::greyLevel(0.04f),
                                           body.getBottomLeft(), false));
    g.fillRoundedRectangle(body, 1.5f);
    g.setGradientFill(juce::ColourGradient(juce::Colour::greyLevel(0.95f), body.getTopLeft(), juce::Colour::greyLevel(0.6f),
                                           body.getTopLeft().translated(0, 4.0f), false));
    g.fillRoundedRectangle(body.getCentreX() - 28.0f, top + 1.5f, 56.0f, 2.5f, 1.0f);
    g.setColour(inserted ? juce::Colour::greyLevel(0.42f) : juce::Colours::black);
    g.fillRoundedRectangle(body.getCentreX() - 25.0f, top + 5.0f, 50.0f, 2.0f, 0.5f);
    g.setColour(juce::Colour::greyLevel(0.06f));
    g.fillRoundedRectangle(body.getRight() + 4.0f, top + 1.5f, 6.0f, 8.0f, 1.0f);
    const auto ledColour = inserted ? juce::Colour::fromFloatRGBA(0.25f, 0.95f, 0.4f, 1.0f)
                         : choosing ? juce::Colours::orange : juce::Colour::greyLevel(0.3f);
    leds::drawLens(g, {body.getRight() + 17.5f, body.getCentreY()}, ledSize::card, ledColour, inserted || choosing ? 1.0f : 0.15f, p);

    g.setFont(fonts::plain(7.0f, true, true));
    g.setColour(p.ink.withAlpha(inserted ? 0.9f : 0.55f));
    g.drawText(model.cardState, juce::Rectangle<float>(92.0f, 9.0f).withCentre({centreX, top + 11.0f + 3.0f + 4.5f}),
               juce::Justification::centred, false);
    if (model.cardDetail.isNotEmpty()) {
        g.setFont(fonts::mono(7.0f));
        g.setColour(p.ink.withAlpha(0.7f));
        g.drawText(model.cardDetail, juce::Rectangle<float>(92.0f, 9.0f).withCentre({centreX, top + 11.0f + 3.0f + 9.0f + 3.0f + 4.5f}),
                   juce::Justification::centred, true);
    }
}

juce::Rectangle<float> PanelComponent::resyncButton() const {
    return juce::Rectangle<float>(96.0f, 14.0f).withCentre({inset + column / 2.0f, (float) bypass.getBottom() + keySpacing + 6.0f});
}

void PanelComponent::paintResync(juce::Graphics& g) const {
    const auto& p = palette();
    const float centreX = resyncButton().getCentreX();
    const float centreY = resyncButton().getCentreY();
    g.setColour(p.ink.withAlpha(0.75f));
    g.setFont(fonts::plain(9.0f, true));
    g.drawText(juce::String::fromUTF8("\xe2\x9f\xb3  RESYNC"), juce::Rectangle<float>(70.0f, 12.0f).withCentre({centreX - 6.0f, centreY}),
               juce::Justification::centred, false);
    const auto badge = juce::Rectangle<float>(9.0f, 11.0f).withCentre({centreX + 36.0f, centreY});
    g.setColour(p.ink.withAlpha(0.4f));
    g.drawRoundedRectangle(badge, 3.0f, 0.5f);
    g.setColour(p.ink.withAlpha(0.75f));
    g.setFont(fonts::mono(8.0f));
    g.drawText("R", badge, juce::Justification::centred, false);
}

juce::Rectangle<float> PanelComponent::undoButton() const {
    const auto font = fonts::plain(9.0f);
    const float left = inset + juce::jmin(text::width(font, model.status), 520.0f) + 8.0f;
    return {left, designHeight - 2.0f - statusHeight + 2.0f, 36.0f, 14.0f};
}

void PanelComponent::paintBottomMargin(juce::Graphics& g) const {
    const auto& p = palette();
    const float top = designHeight - 2.0f - statusHeight;
    g.setColour(p.ink.withAlpha(0.75f));
    g.setFont(fonts::plain(9.0f));
    g.drawText(model.status, juce::Rectangle<float>(inset, top, 520.0f, statusHeight), juce::Justification::centredLeft, true);
    if (model.canUndo) {
        const auto button = undoButton();
        g.setColour(juce::Colours::white.withAlpha(0.55f));
        g.fillRoundedRectangle(button, 3.0f);
        g.setColour(p.ink.withAlpha(0.5f));
        g.drawRoundedRectangle(button, 3.0f, 0.6f);
        g.setColour(p.ink);
        g.drawText("Undo", button, juce::Justification::centred, false);
    }
    // Small engraved note: nothing while connected; UNVERIFIED is only this note.
    const char* tag = model.hardware == HardwareStatus::unverified   ? "UNVERIFIED \xc2\xb7 ADAPTER CONNECTED, EVIL PET NOT HEARD YET"
                    : model.hardware == HardwareStatus::disconnected ? "DISCONNECTED \xc2\xb7 NO USB-MIDI ADAPTER"
                                                                      : nullptr;
    if (tag != nullptr) {
        auto font = fonts::plain(8.0f, true);
        font.setExtraKerningFactor(0.15f);
        g.setFont(font);
        g.setColour(p.ink.withAlpha(0.75f));
        g.drawText(juce::String::fromUTF8(tag), juce::Rectangle<float>(designWidth - inset - 330.0f, top, 330.0f, statusHeight),
                   juce::Justification::centredRight, false);
    }
}

void PanelComponent::mouseUp(const juce::MouseEvent& event) {
    if (model.canUndo && undoButton().contains(event.position)) {
        actions.undo();
        return;
    }
    if (resyncButton().contains(event.position)) {
        actions.resyncKeys();
        return;
    }
    for (int lfo = 1; lfo <= 3; ++lfo)
        if (lfoLedCentre(lfo).getDistanceFrom(event.position) <= ledSize::lfoSelect) {
            actions.selectLfo(lfo);
            return;
        }
}

} // namespace evp
