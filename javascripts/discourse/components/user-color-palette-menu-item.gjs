import Component from "@glimmer/component";
import { action } from "@ember/object";
import { trustHTML } from "@ember/template";
import DButton from "discourse/ui-kit/d-button";
import dConcatClass from "discourse/ui-kit/helpers/d-concat-class";

// 只改这两个存量配色的可见字样；内部配色名（Endfield Archive / Dark）不能动，
// 否则升级时会认不出旧配色，把用户已选的配色删掉。
const ENDFIELD_LABEL_OVERRIDES = Object.freeze({
  "Endfield Archive": "QINGJU Archive",
  "Endfield Archive Dark": "QINGJU Archive Dark",
});

export default class UserColorPaletteMenuItem extends Component {
  get siteStyle() {
    return `--icon-color: ${this.args.colorPalette.accent}`;
  }

  get activeClass() {
    if (this.args.selectedColorPaletteId === this.args.colorPalette.id) {
      return "active";
    }
  }

  // 仅换显示文案：两条存量配色界面上显示 QINGJU，配色 id 与 data-color-palette 保持旧名
  get displayLabel() {
    return (
      ENDFIELD_LABEL_OVERRIDES[this.args.colorPalette?.name] ??
      this.args.colorPalette?.name
    );
  }

  @action
  paletteSelected() {
    this.args.paletteSelected(this.args.colorPalette);
  }

  <template>
    <div
      class="user-color-palette-menu__item"
      data-color-palette={{@colorPalette.name}}
    >
      <DButton
        class={{dConcatClass
          "btn-flat user-color-palette-menu__item-choice"
          this.activeClass
        }}
        style={{trustHTML this.siteStyle}}
        @action={{this.paletteSelected}}
        @icon="circle"
        @translatedLabel={{this.displayLabel}}
      />
    </div>
  </template>
}
